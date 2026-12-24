// Minimal service worker so Ludriva (Ludo 8) is installable as a standalone app.
self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('fetch', (event) => {
  // Let network requests pass through normally (live Socket.IO game).
  if (event.request.method !== 'GET') return;
  event.respondWith(fetch(event.request));
});
