// Serves unpacked apps from Cache storage: `run/<app>/…` (see js/library.js).
// Everything else goes to the network as usual.
const CACHE = "swiftweb-apps";
const run = new URL("run/", self.registration.scope).href;

self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()));
self.addEventListener("fetch", (event) => {
  if (event.request.url.startsWith(run)) event.respondWith(respond(event.request));
});

async function respond(request) {
  const url = new URL(request.url);
  if (url.pathname.endsWith("/")) {
    // The page that starts an app. A new Response, so its relative URLs resolve inside `run/<app>/`.
    const page = await fetch(new URL("runner.html", self.registration.scope));
    return new Response(await page.text(), { status: page.status, headers: { "Content-Type": "text/html; charset=utf-8" } });
  }
  const cache = await caches.open(CACHE);
  return (await cache.match(url.origin + url.pathname)) ?? new Response("Not in this app", { status: 404 });
}
