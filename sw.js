// Service worker: bewaart de app zelf op de telefoon, zodat hij ook zonder bereik opent (bijv. achter in de supermarkt).
// De gegevens (boodschappen, recepten, ...) bewaren index.html en project.html zelf in localStorage; Supabase gaat hier niet doorheen.
//
// Eigen bestanden: eerst het netwerk (zo zie je een nieuwe versie meteen), na 4 seconden of zonder verbinding de bewaarde versie.
// Bibliotheek en lettertypes (vaste versies op een CDN): eerst de bewaarde versie.
// Nieuwe bestanden toegevoegd aan de app? Zet ze in SHELL en verhoog VERSION.
const VERSION = "kookboek-v4";
const SHELL = ["./", "index.html", "project.html", "config.js", "voorraad.js", "manifest.webmanifest?v=2",
  "logo.png", "app-icoon-180.png", "app-icoon-192.png",
  "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.min.js"];
const CDN = ["cdn.jsdelivr.net", "fonts.googleapis.com", "fonts.gstatic.com"];

self.addEventListener("install", e => {
  e.waitUntil(caches.open(VERSION).then(c => Promise.all(SHELL.map(u => c.add(u).catch(() => {})))).then(() => self.skipWaiting()));
});
self.addEventListener("activate", e => {
  e.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(k => k !== VERSION).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});

function fromNetwork(req, timeout){
  return new Promise((resolve, reject) => {
    const t = setTimeout(() => reject(new Error("timeout")), timeout);
    fetch(req).then(res => { clearTimeout(t); resolve(res); }, err => { clearTimeout(t); reject(err); });
  });
}
async function put(req, res){
  if (!res || !(res.ok || res.type === "opaque")) return;
  const c = await caches.open(VERSION);
  await c.put(req, res);
}
async function cached(req){
  const c = await caches.open(VERSION);
  // project.html?event=kerstdiner: de pagina is voor elk project hetzelfde bestand.
  return (await c.match(req)) || (await c.match(req, { ignoreSearch: true })) ||
    (req.mode === "navigate" ? await c.match("index.html") : undefined);
}

self.addEventListener("fetch", e => {
  const req = e.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);

  if (CDN.includes(url.hostname)){
    e.respondWith(cached(req).then(hit => hit || fetch(req).then(res => { put(req, res.clone()); return res; })));
    return;
  }
  if (url.origin !== location.origin) return;   // o.a. Supabase: altijd rechtstreeks

  e.respondWith((async () => {
    try {
      const res = await fromNetwork(req, 4000);
      e.waitUntil(put(req, res.clone()));
      return res;
    } catch (err) {
      const hit = await cached(req);
      if (hit) return hit;
      // Geen bewaarde versie: het netwerk alsnog een kans geven.
      return fetch(req);
    }
  })());
});
