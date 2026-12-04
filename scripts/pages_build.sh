#!/usr/bin/env bash
# Build de Cloudflare Pages para ncdatapredictor.pages.dev (comando de build del proyecto; carpeta de salida: docs).
# Trae las webs de las otras ligas (repos públicos de NCDataPredictor) y las sirve en su carpeta:
#   NBA -> /nba/, Champions -> /champions/, Premier -> /premier/.
# Cada repo pide el redespliegue con el deploy hook y luego comprueba con version.json que su cambio salió
# (scripts/verificar_publicacion.sh); si no salió, vuelve a pedirlo.
#
# Si un clon falla (tras 3 intentos) el build falla a propósito: Cloudflare deja publicada la versión anterior
# completa, en vez de publicar un sitio sin /nba/, /champions/ o /premier/. La verificación de cada repo
# pide otro build después.
set -euo pipefail
tmp=$(mktemp -d)

clonar() {  # clonar REPO DESTINO RAMA
  local i
  for i in 1 2 3; do
    if git clone -q --depth 1 --branch "$3" "https://github.com/NCDataPredictor/$1.git" "$2"; then return 0; fi
    echo "Clon de $1 falló (intento $i); reintento en $((i * 10)) s"
    rm -rf "$2"; sleep $((i * 10))
  done
  echo "ERROR: no se pudo clonar $1 tras 3 intentos: se cancela este build (queda publicada la versión anterior)."
  return 1
}

arbol() { git -C "$1" rev-parse "HEAD:$2" 2>/dev/null || echo ""; }  # hash del contenido de esa carpeta

clonar nba-predictor "$tmp/nba" "${NBA_BRANCH:-main}"
rm -rf docs/nba
cp -r "$tmp/nba/docs" docs/nba
rm -f docs/nba/CNAME
echo "NBA copiada en docs/nba ($(du -sh docs/nba | cut -f1))"

clonar champions-league-predictor "$tmp/ucl" "${UCL_BRANCH:-main}"
rm -rf docs/champions
cp -r "$tmp/ucl/docs/champions" docs/champions
echo "Champions copiada en docs/champions ($(du -sh docs/champions | cut -f1))"

# Su logo va también a docs/logos/premier.png (lo usan la tarjeta de la portada y el menú de modelos de cada liga).
clonar premier-league-predictor "$tmp/epl" "${EPL_BRANCH:-main}"
rm -rf docs/premier
cp -r "$tmp/epl/docs/premier" docs/premier
[ -f docs/premier/logos/premier.png ] && cp docs/premier/logos/premier.png docs/logos/premier.png
echo "Premier copiada en docs/premier ($(du -sh docs/premier | cut -f1))"

# version.json: qué versión de cada repo quedó publicada (la lee scripts/verificar_publicacion.sh).
# "docs" es el hash de git de la carpeta que se publica: si coincide, ese cambio ya está en el sitio.
cat > docs/version.json <<JSON
{
  "construido": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "serie_a": {"commit": "$(git rev-parse HEAD 2>/dev/null || echo "${CF_PAGES_COMMIT_SHA:-}")", "docs": "$(arbol . docs)"},
  "nba": {"commit": "$(git -C "$tmp/nba" rev-parse HEAD)", "docs": "$(arbol "$tmp/nba" docs)"},
  "champions": {"commit": "$(git -C "$tmp/ucl" rev-parse HEAD)", "docs": "$(arbol "$tmp/ucl" docs/champions)"},
  "premier": {"commit": "$(git -C "$tmp/epl" rev-parse HEAD)", "docs": "$(arbol "$tmp/epl" docs/premier)"}
}
JSON
cat docs/version.json
