const V = 'gym-33d16e5d87';
const FILES = ['./', 'body.js', 'fonts/doto.woff2', 'fonts/geist.woff2', 'g/backext.webp', 'g/bar.webp', 'g/barb.webp', 'g/chest.webp', 'g/crunch.webp', 'g/curl.webp', 'g/dumb.webp', 'g/face.webp', 'g/high.webp', 'g/incline.webp', 'g/lat.webp', 'g/legcurl.webp', 'g/legext.webp', 'g/legpress.webp', 'g/mat.webp', 'g/mrow.webp', 'g/push.webp', 'g/rope.webp', 'g/row.webp', 'g/shoulder.webp', 'icon-180.png', 'icon-192.png', 'icon-512.png', 'index.html', 'manifest.webmanifest'];
self.addEventListener('install', e => e.waitUntil(caches.open(V).then(c => c.addAll(FILES.map(f => new Request(f, {cache: 'reload'})))).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x.startsWith('gym-') && x !== V).map(x => caches.delete(x)))).then(() => self.clients.claim())));
self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return;
  e.respondWith(caches.open(V).then(c => c.match(e.request, {ignoreSearch: true})).then(r => r || fetch(e.request)));
});
