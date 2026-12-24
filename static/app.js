/* Ludo 8 - browser client.
 * Talks to the server over Socket.IO. The server is authoritative: this file
 * only sends intents (create / join / roll / move) and renders the state it gets back.
 */
(() => {
  'use strict';

  const LB = window.LudoBoard;
  const ADS = window.LUDO_ADS || {};
  const SVGNS = 'http://www.w3.org/2000/svg';
  const $ = (sel, root = document) => root.querySelector(sel);

  // ------------------------------------------------------------ utilities
  function store(key, val) {
    try {
      if (val === undefined) return localStorage.getItem('ludo.' + key);
      if (val === null) localStorage.removeItem('ludo.' + key);
      else localStorage.setItem('ludo.' + key, val);
    } catch (e) { /* storage blocked: the game still works, just no auto-reconnect */ }
    return null;
  }
  function randomId() {
    const a = new Uint8Array(16);
    (window.crypto || window.msCrypto).getRandomValues(a);
    return Array.from(a, (b) => b.toString(16).padStart(2, '0')).join('');
  }
  function h(tag, props, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(props || {})) {
      if (k === 'class') el.className = v;
      else if (k === 'text') el.textContent = v;
      else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else el.setAttribute(k, v);
    }
    for (const kid of kids) if (kid != null) el.append(kid);
    return el;
  }
  function svgEl(tag, attrs) {
    const el = document.createElementNS(SVGNS, tag);
    for (const [k, v] of Object.entries(attrs || {})) el.setAttribute(k, v);
    return el;
  }
  let toastTimer;
  function toast(msg, isErr) {
    const t = $('#toast');
    t.textContent = msg;
    t.className = 'toast show' + (isErr ? ' err' : '');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { t.className = 'toast'; }, 3200);
  }

  // ----------------------------------------------------------- Sound Effects
  const SFX = (() => {
    let ctx = null;
    let muted = store('muted') === '1';
    let noMoveAlt = 0;
    let stepAlt = 0;
    let captureAlt = 0;
    const FILES = {
      roll: '/static/sounds/roll.mpeg',
      win: '/static/sounds/win.mpeg',
      step: '/static/sounds/step.mp3',
      step2: '/static/sounds/step2.mp3',
      home: '/static/sounds/home.mpeg',
      capture: '/static/sounds/capture.mpeg',
      capture2: '/static/sounds/capture2.mp3',
      nomove: '/static/sounds/nomove.mp3',
      nomove2: '/static/sounds/nomove2.mpeg',
      enter: '/static/sounds/enter.mpeg',
    };
    const clips = {};
    Object.keys(FILES).forEach((k) => {
      const a = new Audio(FILES[k]);
      a.preload = 'auto';
      clips[k] = a;
    });
    const ac = () => {
      if (muted) return null;
      if (!ctx) {
        const C = window.AudioContext || window.webkitAudioContext;
        if (C) ctx = new C();
      }
      if (ctx && ctx.state === 'suspended') ctx.resume().catch(() => { });
      return ctx;
    };
    function tone(freq, dur, type = 'sine', vol = 0.14, delay = 0) {
      const c = ac();
      if (!c) return;
      const t = c.currentTime + delay;
      const o = c.createOscillator();
      const g = c.createGain();
      o.type = type;
      o.frequency.setValueAtTime(freq, t);
      g.gain.setValueAtTime(0.001, t);
      g.gain.exponentialRampToValueAtTime(vol, t + 0.012);
      g.gain.exponentialRampToValueAtTime(0.001, t + dur);
      o.connect(g); g.connect(c.destination);
      o.start(t); o.stop(t + dur + 0.02);
    }
    function play(key, fallback, overlap = false, rate = 1) {
      if (muted) return;
      const base = clips[key];
      if (!base) { if (fallback) fallback(); return; }
      try {
        const a = overlap ? base.cloneNode(true) : base;
        a.currentTime = 0;
        a.playbackRate = rate;
        const p = a.play();
        if (p && typeof p.catch === 'function') p.catch(() => { if (fallback) fallback(); });
      } catch (_) {
        if (fallback) fallback();
      }
    }
    return {
      isMuted: () => muted,
      toggle: () => {
        muted = !muted;
        store('muted', muted ? '1' : '0');
        if (!muted) tone(520, 0.08, 'triangle', 0.12);
        return muted;
      },
      roll: () => play('roll', () => [0, 0.07, 0.15, 0.24, 0.34, 0.45].forEach((d, i) => {
        tone(220 + (i % 3) * 65 + Math.random() * 40, 0.045, 'triangle', 0.09, d);
      })),
      step: () => {
        const useA9 = (stepAlt++ % 2) === 1;
        play(useA9 ? 'step2' : 'step', () => tone(440, 0.055, 'sine', 0.1), false, useA9 ? 1.75 : 1);
      },
      enter: () => play('enter', () => { tone(392, 0.09, 'triangle', 0.13, 0); tone(587, 0.14, 'triangle', 0.14, 0.07); }),
      capture: () => play((captureAlt++ % 2 === 0) ? 'capture' : 'capture2', () => { tone(320, 0.12, 'sawtooth', 0.12, 0); tone(180, 0.2, 'sawtooth', 0.14, 0.08); }),
      home: () => play('home', () => { tone(523, 0.1, 'triangle', 0.14, 0); tone(659, 0.1, 'triangle', 0.14, 0.09); tone(784, 0.18, 'triangle', 0.15, 0.18); }),
      nomove: () => play((noMoveAlt++ % 2 === 0) ? 'nomove' : 'nomove2', () => tone(240, 0.14, 'triangle', 0.1)),
      win: () => play('win', () => [523, 659, 784, 1046].forEach((f, i) => tone(f, 0.22, 'triangle', 0.15, i * 0.1))),
    };
  })();
  const soundBtn = $('#btn-sound');
  if (soundBtn) {
    soundBtn.textContent = SFX.isMuted() ? '🔇' : '🔊';
    soundBtn.addEventListener('click', () => {
      soundBtn.textContent = SFX.toggle() ? '🔇' : '🔊';
    });
  }
  const playerCol = (seat) => (S.B && S.B.colors && S.B.colors[seat]) ? S.B.colors[seat] : LB.COLORS[seat];
  const playerInk = (seat) => (S.B && S.B.ink && S.B.ink[seat]) ? S.B.ink[seat] : LB.INK[seat];
  const swatch = (seat, label) => {
    const s = h('span', { class: 'swatch', text: label == null ? String(seat + 1) : label });
    s.style.background = playerCol(seat);
    s.style.color = playerInk(seat);
    return s;
  };

  // ---------------------------------------------------------------- state
  const S = {
    pid: store('pid') || randomId(),
    uid: null, code: store('room') || null,
    st: null, me: -1,
    count: Math.min(8, Math.max(2, parseInt(store('count'), 10) || 4)),
    B: null, boardKey: null, tok: new Map(),
    rollSeen: null, dieBusy: false, dieTimer: null,
    startEnd: 0, turnEnd: 0,
    adStart: null, adResult: null, adBanner: null, adLobby: null,
    resultTimer: null, resultFor: null, resultDismissed: null, recordedMatch: null,
    wasMyTurn: false,
  };
  store('pid', S.pid);

  // --------------------------------------------------------- Firebase auth UI
  const LA = window.LudoAuth || { ready: false, user: null, profile: null };

  function updateAuthUI(user, profile) {
    const avatarBtn = $('#btn-fb-avatar');
    const profileBtn = $('#btn-topbar-profile');
    const profOut = $('#prof-signed-out');
    const profIn = $('#prof-signed-in');
    if (!avatarBtn && !profileBtn) return;

    if (user) {
      if (avatarBtn) avatarBtn.hidden = false;
      if (profileBtn) profileBtn.hidden = true;
      if (profOut) profOut.hidden = true;
      if (profIn) profIn.hidden = false;
      const profPhoto = $('#prof-photo');
      const profGmail = $('#prof-gmail');
      if (profPhoto) { profPhoto.src = user.photoURL || ''; profPhoto.style.display = user.photoURL ? '' : 'none'; }
      if (profGmail) profGmail.textContent = user.email || user.displayName || 'Google Account';

      const img = $('#fb-avatar-img');
      const icon = $('#fb-avatar-icon');
      if (user.photoURL) {
        img.src = user.photoURL;
        img.style.display = 'block';
        if (icon) icon.style.display = 'none';
      } else {
        img.style.display = 'none';
        if (icon) icon.style.display = '';
      }
      // Pre-fill name from Google profile if not yet set
      const ni = $('#name');
      const gName = (profile && profile.name) || user.displayName || '';
      if (ni && gName && !store('name')) {
        ni.value = gName.slice(0, 16);
        store('name', ni.value);
        const d = $('#profile-pill-name');
        if (d) d.textContent = ni.value.trim() || 'Player';
      }
      // Update account modal stats
      const s = (profile && profile.stats) || {};
      const setT = (id, v) => { const el = document.getElementById(id); if (el) el.textContent = v; };
      setT('acct-matches', s.matches || 0);
      setT('acct-wins', s.wins || 0);
      setT('acct-captures', s.captures || 0);
      setT('acct-name', profile ? profile.name : user.displayName || '');
      setT('acct-email', user.email || '');
      const ap = document.getElementById('acct-photo');
      if (ap) { ap.src = user.photoURL || ''; ap.style.display = user.photoURL ? '' : 'none'; }
      // Leaderboard my-stats
      const lbStats = document.getElementById('lb-my-stats');
      const lbPrompt = document.getElementById('lb-signin-prompt');
      if (lbStats) lbStats.hidden = false;
      if (lbPrompt) lbPrompt.style.display = 'none';
      setT('stat-matches', s.matches || 0);
      setT('stat-wins', s.wins || 0);
      setT('stat-hits', s.captures || 0);
    } else {
      if (avatarBtn) avatarBtn.hidden = true;
      if (profileBtn) profileBtn.hidden = false;
      if (profOut) profOut.hidden = false;
      if (profIn) profIn.hidden = true;
      const lbStats = document.getElementById('lb-my-stats');
      const lbPrompt = document.getElementById('lb-signin-prompt');
      if (lbStats) lbStats.hidden = true;
      if (lbPrompt) lbPrompt.style.display = '';
      store('name', null);
      const pillNm = $('#profile-pill-name');
      if (pillNm) pillNm.textContent = 'Sign in';
    }
  }

  window.addEventListener('ludo-auth', (e) => {
    const { user, profile } = e.detail;
    updateAuthUI(user, profile);
    // Send token to server so it can verify and save stats
    if (user && LA.getIdToken) {
      LA.getIdToken().then((token) => {
        if (token) sock.emit('firebase_token', { token });
      });
    }
  });

  // Google sign-in buttons
  const gSignIn = async () => {
    if (!LA.ready) { toast('Firebase not configured', true); return; }
    try {
      const res = await LA.signIn();
      if (res && res.user && res.user.displayName) {
        const gName = res.user.displayName.slice(0, 16);
        store('name', gName);
        const d = $('#profile-pill-name');
        if (d) d.textContent = gName;
      }
      const mp = $('#modal-profile');
      if (mp) mp.hidden = true;
      toast('Signed in with Google!');
    } catch (e) {
      if (e && e.code === 'auth/unauthorized-domain') {
        toast('Add this domain in Firebase Auth → Authorized domains (or use localhost:5000)', true);
      } else if (e && e.code !== 'auth/popup-closed-by-user') {
        toast('Sign-in failed: ' + (e.message || 'error'), true);
      }
    }
  };
  const lbSigninBtn = $('#lb-btn-signin');
  if (lbSigninBtn) lbSigninBtn.addEventListener('click', gSignIn);
  const profSigninBtn = $('#prof-btn-signin');
  if (profSigninBtn) profSigninBtn.addEventListener('click', gSignIn);
  const profSignoutBtn = $('#prof-btn-signout');
  if (profSignoutBtn) profSignoutBtn.addEventListener('click', async () => {
    if (LA.signOut) await LA.signOut();
    toast('Signed out');
  });

  // Account modal (avatar click → open account modal)
  const modalAccount = $('#modal-account');
  const openAccount = () => { if (modalAccount) modalAccount.hidden = false; };
  const closeAccount = () => { if (modalAccount) modalAccount.hidden = true; };
  const fbAvatarBtn = $('#btn-fb-avatar');
  if (fbAvatarBtn) fbAvatarBtn.addEventListener('click', openAccount);
  const closeAcctBtn = $('#btn-close-account');
  const closeAcctBtn2 = $('#btn-close-account2');
  if (closeAcctBtn) closeAcctBtn.addEventListener('click', closeAccount);
  if (closeAcctBtn2) closeAcctBtn2.addEventListener('click', closeAccount);
  if (modalAccount) modalAccount.addEventListener('click', (e) => { if (e.target === modalAccount) closeAccount(); });
  const signoutBtn = $('#btn-signout');
  if (signoutBtn) signoutBtn.addEventListener('click', async () => {
    if (LA.signOut) await LA.signOut();
    closeAccount();
  });

  // ------------------------------------------------------------------ ads
  /* Ad slots are plain containers. When an Adsterra slot key is configured,
   * each slot renders inside an isolated srcdoc iframe so atOptions / invoke.js
   * can load dynamically without overwriting the page or colliding across slots. */
  function mountAd(container, slotKey) {
    if (!container) return;
    container.replaceChildren();
    const slot = ADS.slots && ADS.slots[slotKey];
    if (slot && slot.key) {
      const host = ADS.host || 'www.highperformanceformat.com';
      const w = Number(slot.width) || 300;
      const hPx = Number(slot.height) || 250;
      const frame = h('iframe', {
        title: 'Advertisement',
        width: String(w),
        height: String(hPx),
        frameborder: '0',
        scrolling: 'no',
        style: `border:0;overflow:hidden;width:${w}px;height:${hPx}px;max-width:100%;display:block;margin:0 auto;`,
      });
      frame.srcdoc = `<!doctype html><html><body style="margin:0;padding:0;overflow:hidden;background:transparent;">` +
        `<script>var atOptions={'key':${JSON.stringify(slot.key)},'format':'iframe','height':${hPx},'width':${w},'params':{}};<\/script>` +
        `<script src="https://${host}/${encodeURIComponent(slot.key)}/invoke.js"><\/script>` +
        `</body></html>`;
      container.append(frame);
    } else if (ADS.placeholders) {
      container.append(h('div', { class: 'ad-placeholder', text: 'Ad space (' + slotKey + ')' }));
    }
  }

  // --------------------------------------------------------------- socket
  const sock = io({ transports: ['websocket', 'polling'] });
  const setConn = (on) => {
    const c = $('#conn');
    c.classList.toggle('on', on);
    $('span', c).textContent = on ? 'Online' : 'Reconnecting...';
  };
  sock.on('connect', () => {
    setConn(true);
    if (S.code) sock.emit('rejoin', { code: S.code, pid: S.pid });
    // Re-send Firebase token on reconnect
    if (LA.ready && LA.getIdToken) {
      LA.getIdToken().then((token) => { if (token) sock.emit('firebase_token', { token }); });
    }
  });
  sock.on('disconnect', () => setConn(false));
  sock.on('joined', (d) => { S.uid = d.uid; S.code = d.code; store('room', d.code); });
  sock.on('state', onState);
  sock.on('error_msg', (d) => toast(d.message, true));
  sock.on('rejoin_failed', () => resetToHome());
  sock.on('kicked', () => { toast('You were removed from the room', true); resetToHome(); });
  sock.on('left', () => resetToHome());

  function resetToHome() {
    S.code = null; S.uid = null; S.st = null; S.me = -1; S.B = null; S.boardKey = null;
    store('room', null);
    clearTimeout(S.resultTimer);
    S.resultFor = null; S.resultDismissed = null;
    S.adStart = S.adResult = S.adBanner = S.adLobby = null;
    $('#ov-start').hidden = true;
    $('#ov-result').hidden = true;
    document.title = BASE_TITLE;
    showScreen('home');
  }

  function showScreen(name) {
    document.body.dataset.screen = name;
    for (const el of document.querySelectorAll('.screen')) el.classList.toggle('active', el.id === 'screen-' + name);
    if (name === 'game' && window.innerWidth <= 820) {
      const ld = $('#log-details');
      if (ld) ld.open = false;
    }
  }

  // ----------------------------------------------------------------- home
  const chips = $('#count-chips');
  for (let n = 2; n <= 8; n++) {
    chips.append(h('button', {
      class: 'chip', role: 'radio', type: 'button', 'aria-checked': String(n === S.count), 'data-n': String(n), text: String(n),
      onclick: () => {
        S.count = n; store('count', String(n));
        for (const c of chips.children) c.setAttribute('aria-checked', String(c.dataset.n === String(n)));
      },
    }));
  }
  const currentName = () => {
    if (LA.ready) {
      return (LA.user ? ((LA.profile && LA.profile.name) || LA.user.displayName || 'Player') : '').trim().slice(0, 16);
    }
    return (store('name') || '').trim().slice(0, 16);
  };
  const updateNameDisplay = () => {
    const d = $('#profile-pill-name');
    if (d) d.textContent = currentName() || 'Sign in';
  };
  updateNameDisplay();

  // Profile modal
  const modalProfile = $('#modal-profile');
  const openProfile = () => {
    if (modalProfile) modalProfile.hidden = false;
  };
  const closeProfile = () => {
    if (modalProfile) modalProfile.hidden = true;
    updateNameDisplay();
  };
  const editProfBtn = $('#btn-edit-profile');
  if (editProfBtn) editProfBtn.addEventListener('click', openProfile);
  const topbarProfBtn = $('#btn-topbar-profile');
  if (topbarProfBtn) topbarProfBtn.addEventListener('click', openProfile);
  const closeProfBtn = $('#btn-close-profile');
  if (closeProfBtn) closeProfBtn.addEventListener('click', closeProfile);
  if (modalProfile) modalProfile.addEventListener('click', (e) => { if (e.target === modalProfile) closeProfile(); });
  updateAuthUI(LA.user, LA.profile);

  // How to play modal
  const modalHowto = $('#modal-howto');
  const openHowto = (e) => { if (e) e.preventDefault(); if (modalHowto) modalHowto.hidden = false; };
  const closeHowto = () => { if (modalHowto) modalHowto.hidden = true; };
  const cardHowto = $('#card-howto');
  if (cardHowto) cardHowto.addEventListener('click', openHowto);
  const navHowto = $('#nav-howto');
  if (navHowto) navHowto.addEventListener('click', openHowto);
  const closeHowtoBtn = $('#btn-close-howto');
  if (closeHowtoBtn) closeHowtoBtn.addEventListener('click', closeHowto);
  const doneHowtoBtn = $('#btn-done-howto');
  if (doneHowtoBtn) doneHowtoBtn.addEventListener('click', closeHowto);
  if (modalHowto) modalHowto.addEventListener('click', (e) => { if (e.target === modalHowto) closeHowto(); });

  // Leaderboard modal
  const modalLb = $('#modal-leaderboard');
  let _lbLoaded = false;
  const openLb = async (e) => {
    if (e) e.preventDefault();
    if (modalLb) modalLb.hidden = false;
    if (_lbLoaded) return;
    _lbLoaded = true;
    // Load leaderboard from Firestore via firebase-auth.js
    const loading = document.getElementById('lb-loading');
    const tableWrap = document.getElementById('lb-table-wrap');
    const empty = document.getElementById('lb-empty');
    if (LA.ready && LA.getLeaderboard) {
      try {
        const rows = await LA.getLeaderboard(20);
        if (loading) loading.hidden = true;
        if (!rows.length) {
          if (empty) empty.style.display = '';
        } else {
          const tbody = document.getElementById('lb-body');
          tbody.replaceChildren();
          rows.forEach((r, idx) => {
            const medal = idx === 0 ? '🥇' : idx === 1 ? '🥈' : idx === 2 ? '🥉' : String(idx + 1);
            const img = r.photo ? `<img src="${r.photo}" width="22" height="22" style="border-radius:50%;vertical-align:middle;margin-right:6px" alt="">` : '';
            const tr = document.createElement('tr');
            tr.innerHTML = `<td>${medal}</td><td>${img}${r.name.replace(/</g, '&lt;')}</td><td>${r.wins}</td><td>${r.matches}</td><td>${r.captures}</td>`;
            tbody.append(tr);
          });
          if (tableWrap) tableWrap.hidden = false;
        }
      } catch (err) {
        if (loading) loading.textContent = 'Could not load leaderboard.';
      }
    } else {
      // Fall back to server API if Firebase not configured client-side
      try {
        const res = await fetch('/api/leaderboard');
        const rows = await res.json();
        if (loading) loading.hidden = true;
        if (!rows.length) {
          if (empty) empty.style.display = '';
        } else {
          const tbody = document.getElementById('lb-body');
          tbody.replaceChildren();
          rows.forEach((r, idx) => {
            const medal = idx === 0 ? '🥇' : idx === 1 ? '🥈' : idx === 2 ? '🥉' : String(idx + 1);
            const tr = document.createElement('tr');
            tr.innerHTML = `<td>${medal}</td><td>${r.name.replace(/</g, '&lt;')}</td><td>${r.wins}</td><td>${r.matches}</td><td>${r.captures}</td>`;
            tbody.append(tr);
          });
          if (tableWrap) tableWrap.hidden = false;
        }
      } catch (err) {
        if (loading) loading.textContent = 'Leaderboard not available (Firebase not configured).';
      }
    }
  };
  const closeLb = () => { if (modalLb) modalLb.hidden = true; };
  const navLb = $('#nav-leaderboard');
  if (navLb) navLb.addEventListener('click', openLb);
  const closeLbBtn = $('#btn-close-leaderboard');
  if (closeLbBtn) closeLbBtn.addEventListener('click', closeLb);
  const closeLbBtn2 = $('#btn-close-lb');
  if (closeLbBtn2) closeLbBtn2.addEventListener('click', closeLb);
  if (modalLb) modalLb.addEventListener('click', (e) => { if (e.target === modalLb) closeLb(); });

  // Nav rooms shortcut
  const navRooms = $('#nav-rooms');
  if (navRooms) {
    navRooms.addEventListener('click', (e) => {
      e.preventDefault();
      codeInput.focus();
      toast('Enter room code or create a room');
    });
  }

  // Fullscreen button
  const fsBtn = $('#btn-fullscreen');
  if (fsBtn) {
    fsBtn.addEventListener('click', () => {
      if (!document.fullscreenElement) {
        document.documentElement.requestFullscreen().catch(() => { });
      } else {
        document.exitFullscreen().catch(() => { });
      }
    });
  }

  const codeInput = $('#join-code');
  codeInput.addEventListener('input', () => { codeInput.value = codeInput.value.toUpperCase().replace(/[^A-Z0-9]/g, ''); });
  codeInput.addEventListener('keydown', (e) => { if (e.key === 'Enter') $('#btn-join').click(); });

  function requireName() {
    if (LA.ready && !LA.user) {
      toast('Please sign in with Google to play', true);
      openProfile();
      return null;
    }
    const name = currentName();
    if (!name) {
      toast('Please sign in with Google first');
      openProfile();
      return null;
    }
    store('name', name);
    updateNameDisplay();
    return name;
  }
  $('#btn-create').addEventListener('click', () => {
    const name = requireName();
    if (!name) return;
    sock.emit('create', {
      name, pid: S.pid, max_players: S.count,
      tokens: parseInt($('#opt-tokens').value, 10), quick: $('#opt-quick').value === '1', mode: $('#opt-mode').value,
    });
  });
  const localBtn = $('#btn-create-local');
  if (localBtn) localBtn.addEventListener('click', () => {
    const name = requireName();
    if (!name) return;
    sock.emit('create', {
      name, pid: S.pid, max_players: S.count, local: true,
      tokens: parseInt($('#opt-tokens').value, 10), quick: $('#opt-quick').value === '1', mode: $('#opt-mode').value,
    });
  });
  $('#btn-join').addEventListener('click', () => {
    const name = requireName();
    if (!name) return;
    const code = codeInput.value.trim();
    if (code.length < 4) { toast('Enter the 5-letter room code'); codeInput.focus(); return; }
    sock.emit('join', { code, name, pid: S.pid });
  });
  const invite = new URLSearchParams(location.search).get('room');
  if (invite) {
    codeInput.value = invite.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 5);
    toast('Press Join room to enter');
    $('#btn-join').focus();
  }

  // ---------------------------------------------------------------- lobby
  const lrMax = $('#lr-max');
  for (let n = 2; n <= 8; n++) lrMax.append(h('option', { value: String(n), text: n + ' players' }));
  const sendConfig = () => sock.emit('config', {
    max_players: parseInt(lrMax.value, 10), tokens: parseInt($('#lr-tokens').value, 10),
    quick: $('#lr-quick').value === '1', mode: $('#lr-mode').value,
  });
  for (const id of ['#lr-max', '#lr-tokens', '#lr-quick', '#lr-mode']) $(id).addEventListener('change', sendConfig);

  $('#btn-bot').addEventListener('click', () => sock.emit('add_bot'));
  $('#btn-start').addEventListener('click', () => sock.emit('start'));
  $('#btn-leave-lobby').addEventListener('click', () => sock.emit('leave'));
  $('#btn-leave-game').addEventListener('click', () => { if (confirm('Leave this match? A bot will take over your seat.')) sock.emit('leave'); });
  $('#btn-leave-result').addEventListener('click', () => sock.emit('leave'));
  $('#btn-again').addEventListener('click', () => sock.emit('again'));
  $('#btn-review').addEventListener('click', () => { S.resultDismissed = S.st && S.st.match_no; $('#ov-result').hidden = true; updatePanels(S.st); });

  async function copyText(text, okMsg) {
    try { await navigator.clipboard.writeText(text); toast(okMsg); }
    catch (e) { window.prompt('Copy this:', text); }
  }
  $('#btn-copy-code').addEventListener('click', () => copyText(S.code, 'Room code copied'));
  const inviteUrl = () => location.origin + '/?room=' + S.code;
  $('#btn-copy-link').addEventListener('click', () => copyText(inviteUrl(), 'Invite link copied'));
  if (navigator.share) {
    $('#btn-share').hidden = false;
    $('#btn-share').addEventListener('click', () => navigator.share({ title: 'Play Ludo with me', text: 'Join my Ludo room ' + S.code, url: inviteUrl() }).catch(() => { }));
  }

  function rulesText(cfg, game) {
    const tokens = game ? game.k : (cfg.tokens || 'auto');
    return [
      (game ? game.n : cfg.max_players) + (game ? ' players' : ' seats'),
      tokens + (tokens === 1 ? ' token each' : ' tokens each'),
      cfg.quick ? 'any roll leaves the yard' : 'roll a 6 to leave the yard',
      cfg.mode === 'ranking' ? 'play on until the full ranking is known' : 'ends when someone wins',
    ].join(' · ');
  }

  function renderLobby(st) {
    const isHost = st.host === S.uid;
    $('#lobby-code').textContent = st.code;
    const n = st.players.length, max = st.cfg.max_players;
    $('#seat-count').textContent = n + ' / ' + max;

    const ul = $('#seats');
    ul.replaceChildren();
    st.players.forEach((p, i) => {
      const isMe = p.uid === S.uid;
      const li = h('li', { class: 'seat' + (isMe ? ' me' : '') }, swatch(i), h('span', { class: 'nm', text: p.name + (isMe ? ' (you)' : '') }));
      if (p.uid === st.host) li.append(h('span', { class: 'tag host', text: '👑 HOST' }));
      if (p.bot) li.append(h('span', { class: 'tag', text: 'BOT' }));
      if (!p.connected) li.append(h('span', { class: 'tag off', text: 'OFFLINE' }));
      if (isHost && !isMe) {
        li.append(h('button', { class: 'x', title: 'Remove', 'aria-label': 'Remove ' + p.name, onclick: () => sock.emit('kick', { uid: p.uid }), text: '✕' }));
      }
      ul.append(li);
    });
    for (let i = n; i < max; i++) {
      const emptyIcon = svgEl('svg', { class: 'seat-empty-ico', viewBox: '0 0 24 24', width: 20, height: 20, fill: 'currentColor' });
      emptyIcon.append(svgEl('path', { d: 'M12 12c2.21 0 4-1.79 4-4s-1.79-4-4-4-4 1.79-4 4 1.79 4 4 4zm0 2c-2.67 0-8 1.34-8 4v2h16v-2c0-2.66-5.33-4-8-4z' }));
      ul.append(h('li', { class: 'seat empty' }, emptyIcon, h('span', { class: 'nm', text: 'Waiting for player ' + (i + 1) + '…' })));
    }

    $('#host-tools').hidden = !isHost;
    $('#btn-bot').disabled = n >= max;
    $('#lobby-rules-host').hidden = !isHost;
    $('#lobby-rules-text').hidden = isHost;
    if (isHost) {
      lrMax.value = String(max);
      $('#lr-tokens').value = String(st.cfg.tokens || 0);
      $('#lr-quick').value = st.cfg.quick ? '1' : '0';
      $('#lr-mode').value = st.cfg.mode;
    } else {
      $('#lobby-rules-text').textContent = rulesText(st.cfg, null);
    }
    const start = $('#btn-start');
    start.hidden = !isHost;
    start.disabled = n < 2;
    const startLbl = $('#btn-start-label');
    const txt = n < 2 ? 'Add a player or bot to start' : 'Start match (' + n + ' players)';
    if (startLbl) startLbl.textContent = txt;
    else start.textContent = txt;
    $('#wait-host').hidden = isHost;
  }

  // ---------------------------------------------------------------- board
  function makeToken(seat, t) {
    const B = S.B;
    const r = B.tr;
    const w = r * 1.12;
    const cy = -r * 0.22;
    const tipY = r * 1.08;
    const f = (v) => v.toFixed(1);
    const pinD = `M 0 ${f(tipY)} C ${f(-w * 0.55)} ${f(tipY - r * 0.45)} ${f(-w)} ${f(cy + r * 0.35)} ${f(-w)} ${f(cy)} A ${f(w)} ${f(w)} 0 1 1 ${f(w)} ${f(cy)} C ${f(w)} ${f(cy + r * 0.35)} ${f(w * 0.55)} ${f(tipY - r * 0.45)} 0 ${f(tipY)} Z`;

    const g = svgEl('g', { class: 'token' });
    const inner = svgEl('g', { class: 'tok-inner' });
    inner.append(
      svgEl('path', { class: 'body', d: pinD, fill: '#f8fafc', stroke: '#1e293b', 'stroke-width': 2.2 }),
      svgEl('circle', { cx: 0, cy: f(cy), r: f(r * 0.72), fill: playerCol(seat), stroke: '#1e293b', 'stroke-width': 1.8 }),
      svgEl('circle', { cx: f(-r * 0.22), cy: f(cy - r * 0.24), r: f(r * 0.22), fill: '#ffffff', 'fill-opacity': 0.32, 'pointer-events': 'none' }),
    );
    const label = svgEl('text', {
      class: 'lbl', x: 0, y: f(cy), 'text-anchor': 'middle', 'dominant-baseline': 'central',
      'font-size': (r * 0.85).toFixed(1), fill: playerInk(seat),
    });
    label.textContent = String(t + 1);
    inner.append(label);
    g.append(
      svgEl('circle', { class: 'hit-area', r: r + 9, fill: 'transparent' }),
      inner,
    );
    g.addEventListener('click', () => {
      if (g.classList.contains('movable')) sock.emit('move', { token: t });
    });
    return g;
  }

  function ensureBoard(st) {
    const g = st.game;
    const viewSeat = st.local ? 0 : Math.max(0, S.me);
    const key = [st.match_no, g.n, g.seg, g.k, viewSeat].join(':');
    if (S.boardKey === key) return;
    S.boardKey = key;
    const B = LB.layout(g.n, g.seg, g.k, g.slots);
    B.safe = g.safe;
    B.rotDeg = LB.boardRotation ? LB.boardRotation(B, viewSeat) : 0;
    S.B = B;
    S.rotDeg = B.rotDeg;
    const svg = $('#board');
    svg.setAttribute('viewBox', B.viewBox || '-500 -500 1000 1000');
    const rotG = svgEl('g', { id: 'board-rot', transform: 'rotate(' + B.rotDeg + ')' });
    rotG.innerHTML = LB.staticSvg(B, st.players);
    const layer = svgEl('g', { id: 'tokens' });
    S.tok = new Map();
    for (let s = 0; s < g.n; s++) {
      for (let t = 0; t < g.k; t++) {
        const el = makeToken(s, t);
        const p = st.players[s].tokens[t];
        S.tok.set(s + ':' + t, { el, seat: s, t, shown: p, target: p, off: [0, 0], scale: 1 });
        layer.append(el);
      }
    }
    rotG.append(layer);
    svg.innerHTML = '';
    svg.append(rotG);
    renderTokens();
    S.rollSeen = null;
    S.adBanner = null;
    S.dieBusy = false;
  }

  function renderTokens() {
    const B = S.B;
    const groups = new Map();
    for (const e of S.tok.values()) {
      e.off = [0, 0]; e.scale = 1;
      const p = e.shown;
      const ringLen = B.ringLen != null ? B.ringLen : B.L;
      if (p >= 0 && p < B.HOME) {
        const slot = B.slots ? B.slots[e.seat] : e.seat;
        const key = p < ringLen ? 'r' + ((slot * B.seg + p) % B.L) : 'l' + e.seat + ':' + (p - ringLen);
        if (!groups.has(key)) groups.set(key, []);
        groups.get(key).push(e);
      }
    }
    for (const list of groups.values()) {
      if (list.length < 2) continue;
      const sl = LB.stackLayout(list.length, B.tr);
      list.forEach((e, i) => { e.off = sl.offsets[i]; e.scale = sl.scale; });
    }
    for (const e of S.tok.values()) {
      const q = B.tokenXY(e.seat, e.shown, e.t);
      e.el.style.transform = 'translate(' + (q.x + e.off[0]).toFixed(1) + 'px,' + (q.y + e.off[1]).toFixed(1) + 'px) scale(' + e.scale + ') rotate(' + (-(S.rotDeg || 0)) + 'deg)';
    }
  }

  function hopToken(el) {
    const inner = el.querySelector('.tok-inner');
    if (inner && inner.animate) {
      inner.animate([
        { transform: 'translateY(0px) scale(1)' },
        { transform: 'translateY(-15px) scale(1.24)', offset: 0.45 },
        { transform: 'translateY(0px) scale(1)' },
      ], { duration: 185, easing: 'cubic-bezier(0.3, 0.9, 0.4, 1)' });
    }
  }

  // Walk tokens one cell at a time with a hop per cell so moves read clearly.
  function stepTokens() {
    if (!S.B) return;
    let changed = false;
    let stepped = false, hit = false, entered = false, homed = false;
    for (const e of S.tok.values()) {
      if (e.shown === e.target) continue;
      changed = true;
      if (e.shown >= 0 && e.target > e.shown && e.target - e.shown <= 8) {
        e.shown += 1;
        stepped = true;
        hopToken(e.el);
        if (S.B && e.shown === S.B.HOME) homed = true;
      } else {
        if (e.target === -1 && e.shown >= 0) {
          e.el.classList.remove('hit'); void e.el.getBoundingClientRect(); e.el.classList.add('hit');
          hit = true;
        } else if (e.shown === -1 && e.target >= 0) {
          entered = true;
          hopToken(e.el);
        }
        e.shown = e.target;
      }
    }
    if (hit) SFX.capture();
    else if (homed) SFX.home();
    else if (entered) SFX.enter();
    else if (stepped && !S.steppedMove) { SFX.step(); S.steppedMove = true; }
    if (!changed) S.steppedMove = false;
    if (changed) renderTokens();
  }
  setInterval(stepTokens, 210);

  // ----------------------------------------------------------------- dice
  const FACE_ROT = {
    1: [0, 0],
    2: [0, -90],
    3: [-90, 0],
    4: [90, 0],
    5: [0, 90],
    6: [0, 180],
  };
  const die = $('#die');
  const dieCube = die.querySelector('.die-cube');
  const dieShadow = die.querySelector('.die-shadow');
  let dieRot = [0, 180];

  function syncDieRadius() {
    const w = die.clientWidth || 56;
    die.style.setProperty('--die-r', (w / 2).toFixed(1) + 'px');
  }
  syncDieRadius();
  window.addEventListener('resize', syncDieRadius);

  function setDie(v) {
    syncDieRadius();
    const rot = FACE_ROT[v] || FACE_ROT[6];
    dieRot = [rot[0], rot[1]];
    if (dieCube) {
      dieCube.style.transform = 'rotateX(' + rot[0] + 'deg) rotateY(' + rot[1] + 'deg)';
    }
  }
  function animateDie(final, done) {
    clearTimeout(S.dieTimer);
    if (S.dieAnim) { try { S.dieAnim.cancel(); } catch (_) { } S.dieAnim = null; }
    if (S.shadowAnim) { try { S.shadowAnim.cancel(); } catch (_) { } S.shadowAnim = null; }
    syncDieRadius();
    S.dieBusy = true;
    SFX.roll();
    die.classList.add('rolling');

    const [sx, sy] = dieRot;
    const [tx, ty] = FACE_ROT[final] || FACE_ROT[6];
    const ex = tx + 360 * (2 + Math.floor(Math.random() * 2));
    const ey = ty + 360 * (2 + Math.floor(Math.random() * 2));
    const mx1 = sx + (ex - sx) * 0.35;
    const my1 = sy + (ey - sy) * 0.35;
    const mx2 = sx + (ex - sx) * 0.72;
    const my2 = sy + (ey - sy) * 0.72;

    const finish = () => {
      S.dieAnim = null;
      S.shadowAnim = null;
      setDie(final);
      die.classList.remove('rolling');
      S.dieBusy = false;
      done();
    };

    if (dieCube && dieCube.animate) {
      const dur = 640;
      const anim = dieCube.animate([
        { transform: `translateY(0px) scale(1) rotateX(${sx}deg) rotateY(${sy}deg) rotateZ(0deg)` },
        { transform: `translateY(-22px) scale(1.26) rotateX(${mx1}deg) rotateY(${my1}deg) rotateZ(-22deg)`, offset: 0.28 },
        { transform: `translateY(2px) scale(0.96) rotateX(${mx2}deg) rotateY(${my2}deg) rotateZ(12deg)`, offset: 0.65 },
        { transform: `translateY(-7px) scale(1.06) rotateX(${ex - 16}deg) rotateY(${ey + 12}deg) rotateZ(-5deg)`, offset: 0.84 },
        { transform: `translateY(0px) scale(1) rotateX(${ex}deg) rotateY(${ey}deg) rotateZ(0deg)` },
      ], { duration: dur, easing: 'cubic-bezier(0.22, 0.88, 0.32, 1)', fill: 'forwards' });
      S.dieAnim = anim;
      if (dieShadow && dieShadow.animate) {
        S.shadowAnim = dieShadow.animate([
          { transform: 'translateZ(calc(-1 * var(--die-r) - 2px)) scale(1)', opacity: 1 },
          { transform: 'translateZ(calc(-1 * var(--die-r) - 2px)) scale(0.68)', opacity: 0.45, offset: 0.28 },
          { transform: 'translateZ(calc(-1 * var(--die-r) - 2px)) scale(1.04)', opacity: 0.95, offset: 0.65 },
          { transform: 'translateZ(calc(-1 * var(--die-r) - 2px)) scale(0.86)', opacity: 0.7, offset: 0.84 },
          { transform: 'translateZ(calc(-1 * var(--die-r) - 2px)) scale(1)', opacity: 1 },
        ], { duration: dur, easing: 'cubic-bezier(0.22, 0.88, 0.32, 1)' });
      }
      anim.onfinish = finish;
      S.dieTimer = setTimeout(() => { if (S.dieBusy) finish(); }, dur + 80);
    } else {
      S.dieTimer = setTimeout(finish, 480);
    }
  }
  setDie(6);
  const doRoll = () => { if (!die.disabled) sock.emit('roll'); };
  die.addEventListener('click', doRoll);
  document.addEventListener('keydown', (e) => {
    if (e.code !== 'Space' || /^(INPUT|SELECT|TEXTAREA|BUTTON)$/.test(document.activeElement.tagName)) return;
    if (!$('#screen-game').classList.contains('active')) return;
    e.preventDefault();
    doRoll();
  });

  // ---------------------------------------------------------------- panels
  const BASE_TITLE = document.title;

  function updatePanels(st) {
    if (!st || !st.game) return;
    const g = st.game;
    const playing = st.phase === 'playing' && !g.over;
    const cur = st.players[g.turn];
    const mine = g.turn === S.me;
    const myRoll = playing && mine && g.phase === 'roll';
    const myMove = playing && mine && g.phase === 'move' && g.moves.length > 0;

    // banner
    let main = '', sub = '';
    if (st.phase === 'starting') { main = 'Get ready…'; }
    else if (st.phase === 'finished' || g.over) { main = 'Match over'; sub = 'Tap to see the results'; }
    else if (g.phase === 'roll') { main = st.local ? cur.name + "'s turn — roll the dice!" : (mine ? 'Your turn — roll the dice!' : cur.name + ' is rolling…'); }
    else if (S.dieBusy) { main = (mine ? 'You are' : cur.name + ' is') + ' rolling…'; }
    else if (!g.moves.length) { main = cur.name + ' rolled a ' + g.dice; sub = 'No move available'; }
    else if (mine) {
      const forced = st.cfg.auto_single && new Set(g.moves.map((m) => m.from)).size === 1;
      main = forced ? 'Moving…' : 'Pick a token to move';
      sub = 'You rolled a ' + g.dice;
    } else { main = cur.name + ' rolled a ' + g.dice; sub = 'choosing a token…'; }
    $('#turn-main').textContent = main;
    $('#turn-sub').textContent = sub;
    $('#turn-dot').style.background = playerCol(g.turn);
    const banner = $('#turn-banner');
    banner.classList.toggle('mine', playing && mine);
    banner.style.cursor = g.over ? 'pointer' : '';
    banner.onclick = g.over ? () => { S.resultDismissed = null; showResults(true); } : null;
    const timer = $('#turn-timer');
    if (st.turn_left != null && playing) {
      timer.hidden = false;
      S.turnEnd = performance.now() + st.turn_left * 1000;
    } else timer.hidden = true;

    // dice
    die.disabled = !myRoll;

    // choices
    const choices = $('#choices');
    choices.replaceChildren();
    const seen = new Set();
    const forcedAuto = st.cfg.auto_single && new Set(g.moves.map((m) => m.from)).size === 1;
    if (myMove && !forcedAuto) {
      for (const m of g.moves) {
        if (seen.has(m.from)) continue;
        seen.add(m.from);
        const hint = m.capture ? 'Capture!' : m.home ? 'Home!' : m.lane ? 'Home lane' : m.enter ? 'Leave yard' : '+' + g.dice;
        choices.append(h('button', { class: 'choice', type: 'button', onclick: () => sock.emit('move', { token: m.token }) },
          swatch(S.me, String(m.token + 1)), h('span', { text: 'Move token ' + (m.token + 1) }), h('small', { text: hint })));
      }
    }
    choices.hidden = choices.children.length === 0;

    // tokens: movable highlight + targets
    const legal = new Set(myMove ? g.legal : []);
    for (const e of S.tok.values()) {
      const movable = e.seat === S.me && legal.has(e.t);
      e.el.classList.toggle('movable', movable);
      if (movable) e.el.parentNode.append(e.el);       // raise above its neighbours
      e.target = st.players[e.seat].tokens[e.t];
    }
    for (let s = 0; s < g.n; s++) {
      const y = document.getElementById('yard-' + s);
      if (y) y.classList.toggle('turn', playing && s === g.turn);
    }

    // players
    const ul = $('#players');
    ul.replaceChildren();
    st.players.forEach((p, i) => {
      const li = h('li', { class: 'prow' + (playing && i === g.turn ? ' turn' : '') + (p.away && !p.bot ? ' gone' : '') },
        swatch(i), h('span', { class: 'nm', text: p.name + (p.uid === S.uid ? ' (you)' : '') }));
      if (p.bot) li.append(h('span', { class: 'tag', text: 'BOT' }));
      else if (!p.connected) li.append(h('span', { class: 'tag off', text: 'OFFLINE' }));
      else if (p.away) li.append(h('span', { class: 'tag off', text: 'AWAY' }));
      const medal = p.rank === 1 ? '🥇 ' : p.rank === 2 ? '🥈 ' : p.rank === 3 ? '🥉 ' : '';
      li.append(h('span', { class: 'sc', text: medal + p.home + '/' + g.k + ' home' }));
      ul.append(li);
    });

    // log
    const log = $('#log');
    if (log) {
      log.replaceChildren();
      for (const e of g.log.slice().reverse().slice(0, 7)) {
        const dot = h('i');
        dot.style.background = playerCol(e.seat);
        log.append(h('li', {}, dot, h('span', { text: e.text })));
      }
    }

    // attention cue when it becomes your turn in a background tab
    const nowMine = myRoll || myMove;
    if (nowMine && !S.wasMyTurn) {
      if (document.hidden) document.title = '🎲 Your turn! – Ludo 8';
      if (navigator.vibrate) { try { navigator.vibrate(40); } catch (e) { /* ignore */ } }
    }
    S.wasMyTurn = nowMine;
  }
  document.addEventListener('visibilitychange', () => { if (!document.hidden) document.title = BASE_TITLE; });

  setInterval(() => {
    const timer = $('#turn-timer');
    if (timer.hidden) return;
    const left = Math.max(0, Math.ceil((S.turnEnd - performance.now()) / 1000));
    timer.textContent = left + 's';
    timer.classList.toggle('low', left <= 8);
  }, 250);

  // -------------------------------------------------------------- overlays
  function renderStartOverlay(st) {
    const ov = $('#ov-start');
    const wasHidden = ov.hidden;
    ov.hidden = false;
    S.startEnd = performance.now() + st.starts_in * 1000;
    $('#countdown').textContent = String(Math.ceil(st.starts_in));
    const row = $('#ov-start-players');
    row.replaceChildren();
    st.players.forEach((p, i) => row.append(h('span', { class: 'seat' }, swatch(i), h('span', { class: 'nm', text: p.name }))));
    $('#ov-start-rules').textContent = rulesText(st.cfg, st.game);
    if (wasHidden) $('#ov-start').scrollTop = 0;
  }
  setInterval(() => {
    if ($('#ov-start').hidden) return;
    $('#countdown').textContent = String(Math.max(0, Math.ceil((S.startEnd - performance.now()) / 1000)));
  }, 200);

  function showResults(force) {
    const st = S.st;
    if (!st || st.phase !== 'finished' || !st.result) return;
    const ov = $('#ov-result');
    const first = st.result[0];
    const iWon = !st.local && first.uid === S.uid;
    $('#res-title').textContent = iWon ? 'You win!' : first.name + ' wins!';
    $('#res-sub').textContent = rulesText(st.cfg, st.game);
    const body = $('#res-body');
    body.replaceChildren();
    for (const r of st.result) {
      const tr = h('tr', { class: r.rank === 1 ? 'win' : '' },
        h('td', { text: String(r.rank) }),
        h('td', {}, h('span', { class: 'who' }, swatch(r.color), h('span', { text: r.name + (r.uid === S.uid ? ' (you)' : '') }))),
        h('td', { text: r.home + '/' + st.game.k }),
        h('td', { text: String(r.stats.captures) }),
        h('td', { text: String(r.stats.sixes) }),
        h('td', { text: String(r.stats.rolls) }));
      body.append(tr);
    }
    const isHost = st.host === S.uid;
    $('#btn-again').hidden = !isHost;
    $('#wait-again').hidden = isHost;
    ov.hidden = false;
    if (force) ov.scrollTop = 0;
  }

  function handleOverlays(st) {
    $('#ov-start').hidden = st.phase !== 'starting';
    if (st.phase === 'starting') renderStartOverlay(st);

    if (st.phase === 'finished' && S.recordedMatch !== st.match_no) {
      SFX.win();
    }
    // Record stats to Firebase immediately when match finishes (once per match_no)
    if (st.phase === 'finished' && S.recordedMatch !== st.match_no && S.me >= 0 && LA.ready && LA.recordMatch) {
      S.recordedMatch = st.match_no;
      const me = st.result && st.result.find((r) => r.uid === S.uid);
      if (me) {
        LA.recordMatch({
          won: me.rank === 1,
          captures: me.stats.captures,
          sixes: me.stats.sixes,
          rolls: me.stats.rolls,
          tokensHome: me.home,
        }).catch((err) => {
          console.error('Failed to save match stats:', err);
          if (err && err.code === 'permission-denied') {
            toast('Firestore permission denied — check Firebase Firestore Rules', true);
          }
        });
      }
    }

    if (st.phase === 'finished') {
      if (S.resultDismissed === st.match_no) return;
      if (S.resultFor === st.match_no) { if (!$('#ov-result').hidden) showResults(false); return; }
      S.resultFor = st.match_no;
      clearTimeout(S.resultTimer);
      // let the final move play out before covering the board
      S.resultTimer = setTimeout(() => showResults(true), S.firstState ? 0 : 1800);
    } else {
      clearTimeout(S.resultTimer);
      $('#ov-result').hidden = true;
      S.resultFor = null; S.resultDismissed = null;
      S.adResult = null;
    }
  }

  // -------------------------------------------------------------- dispatch
  function renderGame(st) {
    showScreen('game');
    ensureBoard(st);
    const g = st.game;
    if (S.rollSeen !== g.roll_id) {
      const first = S.rollSeen === null;
      S.rollSeen = g.roll_id;
      const noMoves = g.phase === 'move' && !g.moves.length;
      if (!first && g.dice) animateDie(g.dice, () => {
        updatePanels(S.st);
        if (noMoves) SFX.nomove();
      });
      else if (g.dice) setDie(g.dice);
    }
    updatePanels(st);
    if (st.phase !== 'starting' && S.adBanner !== st.match_no) {   // banner sits beside the board, never over it
      S.adBanner = st.match_no;
      mountAd($('#ad-banner'), 'banner');
    }
    handleOverlays(st);
  }

  function onState(st) {
    S.firstState = S.st === null;
    S.st = st;
    S.me = st.local && st.game ? st.game.turn : st.players.findIndex((p) => p.uid === S.uid);
    if (S.me < 0) { if (S.uid) resetToHome(); return; }
    if (st.phase === 'lobby') {
      $('#ov-start').hidden = true;
      $('#ov-result').hidden = true;
      S.B = null; S.boardKey = null; S.adBanner = null; S.wasMyTurn = false;
      showScreen('lobby');
      renderLobby(st);
    } else {
      S.adLobby = null;
      renderGame(st);
    }
  }

  setConn(false);
})();
