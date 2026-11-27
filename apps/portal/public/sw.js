/*
 * SERP field app service worker (hand-written, no plugin). MOBILE_ARCHITECTURE §1 step A, §4; modules/fieldapp/README.md.
 * Registered by the field app only, with scope /f/ (the staff portal is never controlled by it).
 *
 *  - App shell: the offline page, the manifest and the icons are cached at install.
 *  - Static assets (/_next/static/...): cache-first in production builds (file names carry a content hash); network-first in
 *    `next dev` (?dev=1), where names do not change with the content.
 *  - Field app pages (/f/...): network-first; a successful page is kept so it opens without signal; with no copy the
 *    offline page is shown. Pages hold only the signed-in user's own working set.
 *  - Never cached: /f/api/* (sync, capabilities), anything not GET, other origins, the staff portal's pages and data.
 *  - Cleared: on sign-out (the page posts {type: 'fa-clear'}), and when a page request ends at the sign-in page (the
 *    session ended), so the next person on the phone does not see the previous user's pages.
 *  - Background Sync (where the browser has it): the 'fa-outbox' sync wakes any open field app page to replay its outbox.
 *    The replay itself runs in the page (lib/fieldapp/outbox.ts); with no page open it waits until the app is opened.
 */
const VERSION = '1';
const SHELL = 'fa-shell-v' + VERSION;
const ASSETS = 'fa-assets';
const PAGES = 'fa-pages';
const OFFLINE = '/f/offline';
const PRECACHE = [OFFLINE, '/f/manifest.webmanifest', '/fa-icons/icon-192.png', '/fa-icons/icon-512.png', '/fa-icons/icon.svg'];
const DEV = new URL(self.location.href).searchParams.get('dev') === '1';
// After a sign-out clear, nothing is cached again until a field app page is opened (the page that signed out keeps
// loading the sign-in screen's files while still controlled by this worker).
let paused = false;

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(SHELL).then((c) => c.addAll(PRECACHE)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if (key.startsWith('fa-shell-') && key !== SHELL) await caches.delete(key);
    }
    await self.clients.claim();
  })());
});

function pageKey(url) {
  return url.origin + url.pathname;
}

function signedOutUrl(url) {
  const p = new URL(url).pathname;
  return p === '/login' || p.startsWith('/session/') || p === '/mfa' || p === '/password';
}

async function clearPages() {
  await caches.delete(PAGES);
}

async function clearAll() {
  for (const key of await caches.keys()) if (key.startsWith('fa-')) await caches.delete(key);
}

async function cacheFirst(request) {
  const cache = await caches.open(ASSETS);
  const hit = await cache.match(request);
  if (hit) return hit;
  const res = await fetch(request);
  if (res.ok && res.type === 'basic') await cache.put(request, res.clone());
  return res;
}

async function networkFirstAsset(request) {
  const cache = await caches.open(ASSETS);
  try {
    const res = await fetch(request);
    if (res.ok && res.type === 'basic') await cache.put(request, res.clone());
    return res;
  } catch (e) {
    const hit = await cache.match(request);
    if (hit) return hit;
    throw e;
  }
}

async function shellAsset(request) {
  const cache = await caches.open(SHELL);
  const hit = await cache.match(request, { ignoreSearch: true });
  const fresh = fetch(request).then(async (res) => {
    if (res.ok && res.type === 'basic') await cache.put(request, res.clone());
    return res;
  }).catch(() => null);
  return hit || (await fresh) || new Response('', { status: 504 });
}

async function page(request) {
  const url = new URL(request.url);
  try {
    const res = await fetch(request);
    if (res.redirected && signedOutUrl(res.url)) {
      await clearPages();
      return res;
    }
    if (res.ok && res.type === 'basic' && !res.redirected) {
      const cache = await caches.open(PAGES);
      await cache.put(pageKey(url), res.clone());
    }
    return res;
  } catch {
    const pages = await caches.open(PAGES);
    const hit = await pages.match(pageKey(url));
    if (hit) return hit;
    const offline = await caches.match(OFFLINE);
    return offline || new Response('Offline', { status: 503, headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
  }
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;
  if (url.pathname.startsWith('/f/api/')) return; // never cached
  const fieldPage = request.mode === 'navigate' && (url.pathname === '/f' || url.pathname.startsWith('/f/'));
  if (fieldPage) paused = false;
  if (paused) return;
  if (url.pathname.startsWith('/_next/static/')) {
    event.respondWith(DEV ? networkFirstAsset(request) : cacheFirst(request));
    return;
  }
  if (url.pathname.startsWith('/fa-icons/') || url.pathname === '/f/manifest.webmanifest') {
    event.respondWith(shellAsset(request));
    return;
  }
  if (fieldPage) {
    event.respondWith(page(request));
  }
  // Everything else (RSC data, the portal, development tooling) goes to the network untouched.
});

/** Keeps the user's own field app pages (and the static files they need) for use without signal. */
async function warm(urls) {
  const pages = await caches.open(PAGES);
  const assets = await caches.open(ASSETS);
  const seen = new Set();
  for (const u of urls) {
    const url = new URL(u, self.location.origin);
    if (url.origin !== self.location.origin || !url.pathname.startsWith('/f/') || url.pathname.startsWith('/f/api/')) continue;
    let res;
    try {
      res = await fetch(url.href, { credentials: 'same-origin', headers: { 'x-fa-background': '1' } });
    } catch {
      return;
    }
    if (res.redirected && signedOutUrl(res.url)) {
      await clearPages();
      return;
    }
    if (!res.ok || res.redirected) continue;
    const html = await res.clone().text();
    await pages.put(pageKey(url), res);
    for (const m of html.matchAll(/\/_next\/static\/[^"'\s)<>\\]+/g)) {
      const asset = m[0];
      if (seen.has(asset)) continue;
      seen.add(asset);
      if (await assets.match(asset)) continue;
      try {
        const a = await fetch(asset, { credentials: 'same-origin' });
        if (a.ok && a.type === 'basic') await assets.put(asset, a);
      } catch {
        // later
      }
    }
  }
}

self.addEventListener('message', (event) => {
  const data = event.data || {};
  const reply = (msg) => event.ports && event.ports[0] && event.ports[0].postMessage(msg);
  if (data.type === 'fa-clear') {
    paused = true;
    event.waitUntil(clearAll().then(() => reply({ type: 'fa-cleared' })));
  } else if (data.type === 'fa-warm' && Array.isArray(data.urls)) {
    event.waitUntil(warm(data.urls.slice(0, 10)).then(() => reply({ type: 'fa-warmed' })));
  }
});

self.addEventListener('sync', (event) => {
  if (event.tag !== 'fa-outbox') return;
  event.waitUntil(self.clients.matchAll({ type: 'window' }).then((list) => {
    for (const c of list) c.postMessage({ type: 'fa-sync' });
  }));
});
