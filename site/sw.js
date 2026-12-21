/* Mainframe phone view service worker. Built by vite.phone.config.ts, which fills in BUILD and FILES. */
const BUILD = "2.6.0-mxxbjjeu";
const FILES = ["/manifest.webmanifest","/theme-init.js","/favicon.svg","/icon-192.png","/icon-512.png","/apple-touch-icon.png","/assets/index-D0pnYkfV.js","/assets/Notes-D_ga9_2c.js","/assets/firebase-XsCMg5Z1.js","/assets/index-CeqJaFg3.css"];
const CACHE = `mainframe-phone-${BUILD}`;

self.addEventListener("install", (event) => {
  // Everything the app needs to start with no signal: the page, its scripts and styles, and the icons.
  event.waitUntil(
    caches
      .open(CACHE)
      .then((cache) => cache.addAll(["/", ...FILES]))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k.startsWith("mainframe-phone-") && k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener("fetch", (event) => {
  const req = event.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  // Firebase sign-in and Firestore go straight to Google; only the app's own files are kept here.
  if (url.origin !== self.location.origin) return;

  if (req.mode === "navigate") {
    // The page itself: the newest from the server, or the saved copy when offline.
    event.respondWith(
      fetch(req)
        .then((res) => {
          if (res.ok) {
            const copy = res.clone();
            caches.open(CACHE).then((c) => c.put("/", copy));
          }
          return res;
        })
        .catch(() => caches.match("/", { ignoreVary: true }).then((hit) => hit || Response.error())),
    );
    return;
  }

  // Scripts, styles and icons: file names change with every build, so a saved copy is always right.
  event.respondWith(
    // ignoreVary: a server that varies on Origin would otherwise never match the module scripts.
    caches.match(req, { ignoreVary: true }).then(
      (hit) =>
        hit ||
        fetch(req).then((res) => {
          if (res.ok && url.pathname.startsWith("/assets/")) {
            const copy = res.clone();
            caches.open(CACHE).then((c) => c.put(req, copy));
          }
          return res;
        }),
    ),
  );
});
