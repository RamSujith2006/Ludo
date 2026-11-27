"""Firebase Admin SDK helper for token verification and Firestore stats.

Requires:
  pip install firebase-admin

Set the environment variable GOOGLE_APPLICATION_CREDENTIALS to the path of your
Firebase service-account JSON key, **or** set FIREBASE_PROJECT_ID and run on
Google Cloud (which uses Application Default Credentials automatically).

If neither is set the module still loads but auth/firestore calls return None,
so the game keeps working without Firebase.
"""
import os
import logging
from typing import Optional

log = logging.getLogger(__name__)

_app = None
_db = None
_auth_mod = None


def _init():
    """Lazy-init Firebase Admin SDK."""
    global _app, _db, _auth_mod
    if _app is not None:
        return
    try:
        import firebase_admin                                    # type: ignore
        from firebase_admin import credentials, firestore, auth  # type: ignore
    except ImportError:
        log.warning("firebase-admin not installed – Firebase features disabled")
        _app = False
        return

    cred_path = os.getenv("GOOGLE_APPLICATION_CREDENTIALS", "")
    project_id = os.getenv("FIREBASE_PROJECT_ID", "")

    try:
        if cred_path and os.path.isfile(cred_path):
            cred = credentials.Certificate(cred_path)
            _app = firebase_admin.initialize_app(cred)
        elif project_id:
            _app = firebase_admin.initialize_app(
                options={"projectId": project_id})
        else:
            log.info("No Firebase credentials – Firebase features disabled")
            _app = False
            return
        _db = firestore.client()
        _auth_mod = auth
        log.info("Firebase Admin SDK initialised (project: %s)",
                 _app.project_id)
    except Exception as exc:
        log.error("Firebase init failed: %s", exc)
        _app = False


def verify_token(id_token: str) -> Optional[dict]:
    """Verify a Firebase ID token. Returns decoded claims dict or None."""
    _init()
    if not _auth_mod:
        return None
    try:
        return _auth_mod.verify_id_token(id_token, check_revoked=True)
    except Exception as exc:
        log.warning("Token verification failed: %s", exc)
        return None


def get_profile(uid: str) -> Optional[dict]:
    """Fetch a user profile from Firestore."""
    _init()
    if not _db:
        return None
    try:
        doc = _db.collection("users").document(uid).get()
        return doc.to_dict() if doc.exists else None
    except Exception as exc:
        log.warning("Firestore get_profile failed: %s", exc)
        return None


def save_profile(uid: str, data: dict) -> bool:
    """Create or update a user profile in Firestore."""
    _init()
    if not _db:
        return False
    try:
        _db.collection("users").document(uid).set(data, merge=True)
        return True
    except Exception as exc:
        log.warning("Firestore save_profile failed: %s", exc)
        return False


def update_stats(uid: str, won: bool, captures: int,
                 sixes: int, rolls: int, tokens_home: int) -> bool:
    """Increment a user's lifetime stats after a match ends."""
    _init()
    if not _db:
        return False
    try:
        from google.cloud.firestore_v1 import Increment   # type: ignore
        ref = _db.collection("users").document(uid)
        ref.set({
            "stats": {
                "matches":     Increment(1),
                "wins":        Increment(1 if won else 0),
                "captures":    Increment(captures),
                "sixes":       Increment(sixes),
                "rolls":       Increment(rolls),
                "tokens_home": Increment(tokens_home),
            }
        }, merge=True)
        return True
    except Exception as exc:
        log.warning("Firestore update_stats failed: %s", exc)
        return False


def get_leaderboard(limit: int = 20) -> list:
    """Return top players sorted by wins."""
    _init()
    if not _db:
        return []
    try:
        docs = (
            _db.collection("users")
            .order_by("stats.wins", direction="DESCENDING")
            .limit(limit)
            .stream()
        )
        result = []
        for doc in docs:
            d = doc.to_dict()
            stats = d.get("stats", {})
            result.append({
                "uid":      doc.id,
                "name":     d.get("name", "Player"),
                "photo":    d.get("photo", ""),
                "matches":  stats.get("matches", 0),
                "wins":     stats.get("wins", 0),
                "captures": stats.get("captures", 0),
            })
        return result
    except Exception as exc:
        log.warning("Firestore get_leaderboard failed: %s", exc)
        return []
