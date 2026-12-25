// Minimal service worker so Ludriva (Ludo 8) is installable as a standalone app
// without intercepting live Socket.IO or asset requests.
self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});
