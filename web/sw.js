// Lets browsers offer "install" for the web game. It caches nothing: every
// request goes to the network as usual (Flutter handles its own files).
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));
self.addEventListener('fetch', () => {});
