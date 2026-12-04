/* Dirección vieja (4-dic-2026): solo queda https://ncdatapredictor.pages.dev. El proyecto de Cloudflare viejo
   (seriea-predictor.pages.dev) ya no se actualiza; quien entre allí pasa a la misma página del sitio nuevo y se
   lleva lo guardado en ese navegador (Mis picks, combinadas, tema...) en #migrar=, igual que se hizo con la NBA.
   En el sitio nuevo, el mismo archivo recibe #migrar=: une Mis picks y combinadas sin duplicar y copia el resto
   solo si aquí no hay nada. Va después de /cuenta.js para que lo importado también se sincronice con la cuenta. */
(function () {
  const VIEJO = /(^|\.)seriea-predictor\.pages\.dev$/;
  const CLAVE = /^(sap-[a-z-]+|ncdp-[a-z-]+|tarj)$/;
  const LISTAS = new Set(["sap-mine", "sap-combis"]);
  const b64 = s => btoa(unescape(encodeURIComponent(s)));
  const unb64 = s => decodeURIComponent(escape(atob(s)));

  if (VIEJO.test(location.hostname)) {
    const src = {};
    try { for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (CLAVE.test(k)) src[k] = localStorage.getItem(k); } } catch (e) {}
    let dest = "https://ncdatapredictor.pages.dev" + location.pathname + location.search;
    if (Object.keys(src).length) dest += "#migrar=" + encodeURIComponent(b64(JSON.stringify(src)));
    else if (location.hash && !location.hash.startsWith("#migrar=")) dest += location.hash;
    location.replace(dest);
    return;
  }

  const m = /^#migrar=([^&]+)/.exec(location.hash);
  if (!m) return;
  try {
    const src = JSON.parse(unb64(decodeURIComponent(m[1])));
    for (const [k, v] of Object.entries(src || {})) {
      if (!CLAVE.test(k) || typeof v !== "string") continue;
      if (LISTAS.has(k)) {
        let cur = [], add = [];
        try { cur = JSON.parse(localStorage.getItem(k) || "[]"); } catch (e) {}
        try { add = JSON.parse(v); } catch (e) {}
        if (!Array.isArray(cur)) cur = [];
        if (!Array.isArray(add)) continue;
        const vistos = new Set(cur.map(x => JSON.stringify(x)));
        const nuevos = add.filter(x => !vistos.has(JSON.stringify(x)));
        if (nuevos.length) localStorage.setItem(k, JSON.stringify(cur.concat(nuevos)));
      } else if (localStorage.getItem(k) == null) {
        localStorage.setItem(k, v);
      }
    }
  } catch (e) {}
  try { history.replaceState(null, "", location.pathname + location.search); } catch (e) {}
})();
