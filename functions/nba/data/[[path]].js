// Datos de la NBA (/nba/data/*) desde R2, sin gastar builds de Cloudflare Pages (22-dic-2026).
// Los sube .github/workflows/datos-r2.yml de nba-predictor cada vez que cambian. Si el proyecto no tiene el enlace
// DATOS (bucket de R2), si el archivo no está allí o si R2 falla, se entrega la copia que trae el build
// (scripts/pages_build.sh), así que para volver atrás basta con quitar el enlace. La cabecera x-datos dice de dónde salió.
const TIPOS = { json: "application/json; charset=utf-8", bin: "application/octet-stream" };

export async function onRequest({ request, env, params, next }) {
  if (!env.DATOS || (request.method !== "GET" && request.method !== "HEAD")) return next();
  const ruta = (params.path || []).join("/");
  let obj = null;
  try {
    obj = await env.DATOS.get(`nba/data/${ruta}`);
  } catch (e) {
    console.error("R2:", e.message);
  }
  if (!obj) return next();
  const h = new Headers({
    "content-type": TIPOS[ruta.split(".").pop()] || "application/octet-stream",
    "cache-control": "no-cache",
    "access-control-allow-origin": "*", // como los archivos de Pages: el widget de iPhone los lee desde otro origen
    "x-datos": "r2",
    etag: obj.httpEtag,
  });
  return new Response(request.method === "HEAD" ? null : obj.body, { headers: h });
}
