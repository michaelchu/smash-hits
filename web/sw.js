// The web builder supplies a content revision and the static asset list.
const cacheName = "smash-hits-" + REVISION;
self.addEventListener("install", event => {
  event.waitUntil(caches.open(cacheName).then(cache => cache.addAll(ASSETS)));
});

// Let existing games finish before replacing the entire engine/pack pair.
self.addEventListener("activate", event => {
  event.waitUntil(caches.keys().then(keys => Promise.all(keys
    .filter(key => key.startsWith("smash-hits-") && key !== cacheName)
    .map(key => caches.delete(key)))));
});

self.addEventListener("fetch", event => {
  const url = new URL(event.request.url);
  if (event.request.method !== "GET" || url.origin !== location.origin) return;
  const path = url.pathname === "/" ? "/index.html" : url.pathname;
  if (!ASSETS.includes(path)) return;
  event.respondWith(caches.open(cacheName).then(async cache =>
    await cache.match(path) || fetch(event.request)));
});
