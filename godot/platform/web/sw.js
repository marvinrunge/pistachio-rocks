// Retires the service worker of the old React version of the game.
//
// That version registered /sw.js (vite-plugin-pwa) for the whole site and
// serves its cached pages, so returning players never reach the Godot build,
// whose own worker is index.service.worker.js. Browsers check /sw.js for
// updates; this file is that update. It takes over at once, deletes the old
// caches, unregisters itself and reloads open tabs, which then load the game
// from the network and register Godot's worker.
//
// Copied next to index.html by .github/workflows/web.yml. Never registered by
// the current game. Keep it deployed for as long as old installs may be around.

self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.map((key) => caches.delete(key)));
    await self.registration.unregister();
    const windows = await self.clients.matchAll({ type: 'window' });
    await Promise.all(windows.map((client) => client.navigate(client.url).catch(() => undefined)));
  })());
});
