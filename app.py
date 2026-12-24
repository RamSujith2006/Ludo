"""Ludo 8 - Flask + Flask-SocketIO web server.

Run locally:      python app.py
Run in production: gunicorn --worker-class gthread --threads 100 --workers 1 app:app

Game state lives in memory, so run exactly ONE worker process (see README for
how to scale out with a message queue + shared store).
"""
import os
import re
import threading

from flask import Flask, Response, abort, jsonify, redirect, render_template, request, send_from_directory
from flask_socketio import SocketIO
from werkzeug.middleware.proxy_fix import ProxyFix

from rooms import Hub, Settings
import firebase_auth as fb

app = Flask(__name__)
app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)
app.config["SECRET_KEY"] = os.getenv("SECRET_KEY", "dev-only-change-me")

origins = [o.strip() for o in os.getenv("LUDO_ALLOWED_ORIGINS", "").split(",") if o.strip()]
socketio = SocketIO(app, async_mode="threading",
                    cors_allowed_origins=origins or "*",
                    ping_interval=20, ping_timeout=30)


# ----------------------------------------------------------------- ads
def _ad_slot(key_env: str, default_key: str = "", default_src: str = "",
             default_w: int = 300, default_h: int = 250) -> dict:
    key = os.getenv(key_env, default_key).strip()
    if not key or not re.fullmatch(r"[A-Za-z0-9_-]{8,64}", key):
        return {}
    src = os.getenv(f"{key_env}_SRC", default_src).strip()
    if not src:
        host = os.getenv("ADSTERRA_SCRIPT_HOST", "www.highperformanceformat.com").strip()
        if not re.fullmatch(r"[A-Za-z0-9.-]+", host):
            host = "www.highperformanceformat.com"
        src = f"https://{host}/{key}/invoke.js"
    try:
        w = int(os.getenv(f"{key_env}_WIDTH", default_w))
        h = int(os.getenv(f"{key_env}_HEIGHT", default_h))
    except ValueError:
        w, h = default_w, default_h
    return {"key": key, "src": src, "width": w, "height": h}


ADS = {
    "provider": os.getenv("AD_PROVIDER", "adsterra").strip() or "adsterra",
    "head_html": os.getenv("AD_HEAD_HTML", "").strip(),
    "slots": {
        "pregame": _ad_slot("ADSTERRA_SLOT_PREGAME"),
        "postgame": _ad_slot("ADSTERRA_SLOT_POSTGAME"),
        "banner": _ad_slot(
            "ADSTERRA_SLOT_BANNER",
            default_key="757310b35eb8bbda270744af078b87b2",
            default_src="https://czernik.org/22/757310b35eb8bbda270744af078b87b2",
            default_w=300,
            default_h=250,
        ),
    },
    # Show a labelled empty box only when explicitly enabled via LUDO_AD_PLACEHOLDERS=1.
    "placeholders": os.getenv("LUDO_AD_PLACEHOLDERS", "0") == "1",
}


# -------------------------------------------------------------- sockets
class SocketTransport:
    def __init__(self, sio):
        self.sio = sio

    def emit(self, event, payload, room=None, sid=None):
        self.sio.emit(event, payload, to=room or sid)

    def join(self, sid, code):
        self.sio.server.enter_room(sid, code, namespace="/")

    def leave(self, sid, code):
        self.sio.server.leave_room(sid, code, namespace="/")


hub = Hub(SocketTransport(socketio), Settings.from_env())

# ---------------------------------------------------------------- firebase
import firebase_auth as fb   # noqa: E402  (import after app/hub)


@socketio.on("firebase_token")
def _fb_token(data=None):
    """Client sends its Firebase ID token right after connecting.
    We verify it, attach the Firebase UID to the player so the hub can
    save stats to Firestore when the match ends.
    """
    token = (data or {}).get("token", "")
    if not token:
        return
    claims = fb.verify_token(token)
    if not claims:
        return
    hub.attach_firebase(request.sid, claims.get("uid", ""),
                        claims.get("name", ""), claims.get("picture", ""))


@socketio.on("create")
def _create(data=None):
    hub.create(request.sid, data or {})


@socketio.on("join")
def _join(data=None):
    hub.join(request.sid, data or {})


@socketio.on("rejoin")
def _rejoin(data=None):
    hub.rejoin(request.sid, data or {})


@socketio.on("config")
def _config(data=None):
    hub.configure(request.sid, data or {})


@socketio.on("add_bot")
def _add_bot(data=None):
    hub.add_bot(request.sid)


@socketio.on("kick")
def _kick(data=None):
    hub.kick(request.sid, str((data or {}).get("uid", "")))


@socketio.on("start")
def _start(data=None):
    _ensure_scheduler()
    hub.start(request.sid)


@socketio.on("roll")
def _roll(data=None):
    hub.roll(request.sid)


@socketio.on("move")
def _move(data=None):
    hub.move(request.sid, (data or {}).get("token"))


@socketio.on("again")
def _again(data=None):
    hub.again(request.sid)


@socketio.on("leave")
def _leave(data=None):
    hub.leave(request.sid)


@socketio.on("disconnect")
def _disconnect(*_args):
    hub.disconnect(request.sid)


_scheduler_lock = threading.Lock()
_scheduler_pid = None


def _scheduler():
    """Drives bots, turn timers, the pre-game countdown and room cleanup."""
    while True:
        socketio.sleep(0.25)
        try:
            hub.tick_all()
        except Exception:                      # never let the loop die
            app.logger.exception("scheduler tick failed")


def _ensure_scheduler():
    """Start the background scheduler inside the current worker process."""
    global _scheduler_pid
    pid = os.getpid()
    if _scheduler_pid == pid:
        return
    with _scheduler_lock:
        if _scheduler_pid != pid:
            _scheduler_pid = pid
            socketio.start_background_task(_scheduler)


_ensure_scheduler()


@app.before_request
def _before_req():
    _ensure_scheduler()


@socketio.on("connect")
def _connect(*_args):
    _ensure_scheduler()


# --------------------------------------------------------------- routes
@app.route("/")
def index():
    return render_template("index.html", ads=ADS)


@app.route("/rules")
def rules():
    return render_template("rules.html", ads=ADS)


@app.route("/about")
def about():
    return render_template("about.html", ads=ADS)


@app.route("/terms")
def terms():
    return render_template("terms.html", ads=ADS)


@app.route("/contact")
def contact():
    return render_template("contact.html", ads=ADS)


@app.route("/privacy")
def privacy():
    return render_template("privacy.html", ads=ADS)


@app.route("/ads.txt")
def ads_txt():
    """Served when AD_TXT_CONTENT is configured for the active ad network."""
    content = os.getenv("AD_TXT_CONTENT", "").strip()
    if not content:
        abort(404)
    return Response(content + "\n", mimetype="text/plain")


@app.route("/robots.txt")
def robots_txt():
    base = request.url_root.rstrip("/")
    body = f"User-agent: *\nAllow: /\nSitemap: {base}/sitemap.xml\n"
    return Response(body, mimetype="text/plain")


@app.route("/sitemap.xml")
def sitemap_xml():
    base = request.url_root.rstrip("/")
    xml = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        f"  <url><loc>{base}/</loc><changefreq>weekly</changefreq><priority>1.0</priority></url>\n"
        f"  <url><loc>{base}/rules</loc><changefreq>monthly</changefreq><priority>0.8</priority></url>\n"
        f"  <url><loc>{base}/about</loc><changefreq>monthly</changefreq><priority>0.7</priority></url>\n"
        f"  <url><loc>{base}/privacy</loc><changefreq>monthly</changefreq><priority>0.5</priority></url>\n"
        f"  <url><loc>{base}/terms</loc><changefreq>monthly</changefreq><priority>0.5</priority></url>\n"
        f"  <url><loc>{base}/contact</loc><changefreq>monthly</changefreq><priority>0.5</priority></url>\n"
        "</urlset>\n"
    )
    return Response(xml, mimetype="application/xml")


@app.route("/google0e97bd0ffd7dac39.html")
def google_verify():
    return Response("google-site-verification: google0e97bd0ffd7dac39.html", mimetype="text/html")


@app.route("/favicon.ico")
def favicon():
    return send_from_directory(app.static_folder, "logo.jpg", mimetype="image/jpeg")


@app.route("/sw.js")
def service_worker():
    return send_from_directory(app.static_folder, "sw.js", mimetype="application/javascript")


@app.route("/download")
def download_app():
    """Serve the Android APK or redirect to APP_DOWNLOAD_URL / GitHub Release."""
    apk_dir = os.path.join(app.static_folder, "downloads")
    apk_name = "ludriva-ludo8.apk"
    if os.path.isfile(os.path.join(apk_dir, apk_name)):
        return send_from_directory(apk_dir, apk_name, as_attachment=True)
    external = os.getenv(
        "APP_DOWNLOAD_URL",
        "https://github.com/RamSujith2006/Ludo/releases/download/app-latest/ludriva-ludo8.apk",
    ).strip()
    if external:
        return redirect(external, code=302)
    abort(404)


@app.route("/healthz")
def healthz():
    return jsonify(status="ok", **hub.health())


@app.route("/api/leaderboard")
def api_leaderboard():
    """Return top players from Firestore (or empty list if Firebase not set up)."""
    import firebase_auth as fb
    limit = min(int(request.args.get("limit", 20)), 100)
    return jsonify(fb.get_leaderboard(limit))


@app.after_request
def _headers(resp):
    resp.headers.setdefault("X-Content-Type-Options", "nosniff")
    resp.headers.setdefault("Referrer-Policy", "strict-origin-when-cross-origin")
    return resp


if __name__ == "__main__":
    socketio.run(app, host=os.getenv("HOST", "0.0.0.0"),
                 port=int(os.getenv("PORT", "5000")),
                 allow_unsafe_werkzeug=True, use_reloader=False)
