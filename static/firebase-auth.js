/* ===================================================================
 * Ludo Party – Firebase Auth + Firestore client
 * Loaded after firebase-config.js and the Firebase SDK scripts.
 * Exposes window.LudoAuth for use by app.js.
 * =================================================================== */
(() => {
  'use strict';

  const cfg = window.FIREBASE_CONFIG;
  if (!cfg || !cfg.apiKey) {
    window.LudoAuth = { ready: false, user: null, profile: null };
    return;
  }

  // ---------------------------------------------------------------- init
  firebase.initializeApp(cfg);
  const auth     = firebase.auth();
  const db       = firebase.firestore();
  const provider = new firebase.auth.GoogleAuthProvider();

  const LA = { ready: true, user: null, profile: null };
  window.LudoAuth = LA;

  function _dispatch() {
    window.dispatchEvent(
      new CustomEvent('ludo-auth', { detail: { user: LA.user, profile: LA.profile } })
    );
  }

  // ---------------------------------------------------------------- auth state
  auth.onAuthStateChanged(async (user) => {
    LA.user = user;
    if (user) {
      const ref  = db.collection('users').doc(user.uid);
      const snap = await ref.get();
      if (snap.exists) {
        LA.profile = snap.data();
      } else {
        LA.profile = {
          name:      user.displayName || 'Player',
          photo:     user.photoURL    || '',
          email:     user.email       || '',
          createdAt: firebase.firestore.FieldValue.serverTimestamp(),
          stats:     { matches: 0, wins: 0, captures: 0, sixes: 0, rolls: 0, tokens_home: 0 },
        };
        await ref.set(LA.profile);
      }
    } else {
      LA.profile = null;
    }
    _dispatch();
  });

  // ---------------------------------------------------------------- public API
  LA.signIn = () => auth.signInWithPopup(provider);

  LA.signOut = () => auth.signOut();

  LA.getIdToken = () =>
    auth.currentUser ? auth.currentUser.getIdToken(false) : Promise.resolve(null);

  LA.updateDisplayName = async (name) => {
    if (!auth.currentUser) return;
    await db.collection('users').doc(auth.currentUser.uid)
            .set({ name }, { merge: true });
    LA.profile = { ...LA.profile, name };
    _dispatch();
  };

  LA.recordMatch = async (result) => {
    if (!auth.currentUser) return;
    const inc = firebase.firestore.FieldValue.increment;
    const ref = db.collection('users').doc(auth.currentUser.uid);
    await ref.set({
      stats: {
        matches:     inc(1),
        wins:        inc(result.won ? 1 : 0),
        captures:    inc(result.captures    || 0),
        sixes:       inc(result.sixes       || 0),
        rolls:       inc(result.rolls       || 0),
        tokens_home: inc(result.tokensHome  || 0),
      },
    }, { merge: true });
    // Refresh profile cache
    const snap = await ref.get();
    if (snap.exists) LA.profile = snap.data();
    _dispatch();
  };

  LA.getLeaderboard = async (n = 20) => {
    try {
      const snap = await db.collection('users')
        .orderBy('stats.wins', 'desc')
        .limit(n)
        .get();
      return snap.docs.map(d => {
        const data = d.data(), s = data.stats || {};
        return {
          uid:      d.id,
          name:     data.name  || 'Player',
          photo:    data.photo || '',
          matches:  s.matches  || 0,
          wins:     s.wins     || 0,
          captures: s.captures || 0,
        };
      });
    } catch (e) {
      console.error('Leaderboard fetch failed', e);
      return [];
    }
  };
})();
