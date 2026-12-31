// Where unpacked apps live: the browser's Cache storage, one folder per app under `run/`.
// The service worker (sw.js) serves that folder, so an app loads its files by relative URL
// just as it would from a web server.
import { contentType, openBundle } from "./bundle.js";

const CACHE = "swiftweb-apps";
const root = new URL("../run/", import.meta.url);

export const runURL = (key) => new URL(`${key}/`, root);

/** Unpacks a bundle. `origin` is "uploaded" or "published"; the two never overwrite each other. */
export async function install(buffer, origin) {
  const { info, entries } = await openBundle(buffer);
  const key = `${origin}-${info.id}`;
  await remove(key);

  const cache = await caches.open(CACHE);
  const put = async (name, bytes) => cache.put(new URL(name, runURL(key)), new Response(bytes, {
    headers: { "Content-Type": contentType(name), "Content-Length": String(bytes.length) },
  }));
  await Promise.all(entries.filter((e) => e.name !== "bundle.json").map(async (e) => put(e.name, await e.bytes())));
  // Written last: an app is listed only once all of its files are in place.
  const app = { ...info, key, origin };
  await put("bundle.json", new TextEncoder().encode(JSON.stringify(app)));
  return app;
}

export async function installed() {
  const cache = await caches.open(CACHE);
  const requests = (await cache.keys()).filter((request) => request.url.endsWith("/bundle.json"));
  return Promise.all(requests.map(async (request) => (await cache.match(request)).json()));
}

export async function remove(key) {
  const cache = await caches.open(CACHE);
  const prefix = runURL(key).href;
  const mine = (await cache.keys()).filter((request) => request.url.startsWith(prefix));
  await Promise.all(mine.map((request) => cache.delete(request)));
}

/** The apps published with the site (apps/index.json). */
export async function published() {
  const response = await fetch(new URL("../apps/index.json", import.meta.url), { cache: "no-cache" });
  return response.ok ? (await response.json()).apps : [];
}

/** Makes sure this browser holds the current version of a published app. */
export async function fetchPublished(entry) {
  const current = (await installed()).find((app) => app.key === `published-${entry.id}`);
  if (current?.version === entry.version) return current;
  const url = new URL(`../apps/${entry.file}?v=${entry.version}`, import.meta.url);
  const response = await fetch(url);
  if (!response.ok) throw new Error(`${entry.name} could not be downloaded (${response.status}).`);
  return install(await response.arrayBuffer(), "published");
}
