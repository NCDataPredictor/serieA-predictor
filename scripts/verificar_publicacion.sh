#!/usr/bin/env bash
# Comprueba que ncdatapredictor.pages.dev ya publica la última versión de la web de un repo y, si no, vuelve a
# pedir el build con el deploy hook (hasta 4 veces, cada ~12 min). Lo usan las acciones "Actualizar NCData
# Predictor" de los cuatro repos (Serie A, NBA, Champions, Premier); se descarga de este repo (público).
#
# Uso (dentro del checkout del repo, en GitHub Actions):
#   HOOK=... PEDIR_YA=1 bash verificar_publicacion.sh CLAVE CARPETA
#     CLAVE: serie_a | nba | champions | premier   (la entrada de docs/version.json que escribe pages_build.sh)
#     CARPETA: la carpeta que se publica (docs, docs/champions, docs/premier)
#     SIN=docs/data (opcional): carpeta de datos que la web lee de R2; sus cambios no necesitan build
#     PEDIR_YA=1: pide un build al empezar (si nadie lo pidió aún). Con 0 primero espera el que ya está en camino.
#
# Por qué: Cloudflare Pages (plan gratis) hace un build a la vez en toda la cuenta y descarta los que quedan en
# cola si llega otro más nuevo; además a veces un build falla o se queda colgado. Si varios repos piden builds a
# la vez, alguno puede no salir nunca. Esta comprobación asegura que el último cambio de cada repo termine publicado.
set -uo pipefail
clave=$1; carpeta=$2
url="${SITIO:-https://ncdatapredictor.pages.dev}/version.json"
vueltas=${VUELTAS:-24}   # 24 x 30 s = 12 min de espera por intento
intentos=${INTENTOS:-4}

objetivo() {  # contenido de la carpeta en la punta actual de main (si llegó un commit nuevo, se espera ese)
  git fetch -q --depth=1 origin main 2>/dev/null && git rev-parse "FETCH_HEAD:$carpeta" 2>/dev/null || git rev-parse "HEAD:$carpeta"
}
publicado() {
  curl -fsS -H 'Cache-Control: no-cache' "$url?t=$(date +%s%N)" 2>/dev/null | jq -r --arg k "$clave" '.[$k].docs // empty' 2>/dev/null
}
igual_sin() {  # con SIN: ¿lo publicado solo se diferencia de main dentro de esa carpeta?
  local pub
  pub=$(curl -fsS -H 'Cache-Control: no-cache' "$url?t=$(date +%s%N)" 2>/dev/null | jq -r --arg k "$clave" '.[$k].commit // empty' 2>/dev/null)
  [ -n "$pub" ] || return 1
  git fetch -q --depth=1 origin "$pub" 2>/dev/null || return 1
  git fetch -q --depth=1 origin main 2>/dev/null || return 1
  git diff --quiet "$pub" FETCH_HEAD -- "$carpeta" ":(exclude)$SIN"
}
esta() {
  quiero=$(objetivo)
  if [ -n "${SIN:-}" ] && igual_sin; then return 0; fi
  [ -n "$quiero" ] && [ "$(publicado)" = "$quiero" ]
}
pedir() {
  if [ -z "${HOOK:-}" ]; then echo "::warning::Sin el secreto CF_DEPLOY_HOOK_NCDATA: no se puede pedir el build."; return; fi
  if curl -fsS -X POST "$HOOK" > /dev/null; then echo "Build pedido a Cloudflare ($(date -u +%H:%M) UTC)."
  else echo "::warning::El deploy hook de Cloudflare falló"; fi
}

if esta; then echo "$clave ya está publicado en el sitio ($quiero)."; exit 0; fi
echo "Esperando que $url publique $clave con docs=$quiero (publicado ahora: $(publicado || true))"
[ "${PEDIR_YA:-0}" = 1 ] && pedir
for intento in $(seq 1 "$intentos"); do
  for _ in $(seq 1 "$vueltas"); do
    sleep 30
    if esta; then echo "Publicado ✓ ($clave, intento $intento, $(date -u +%H:%M) UTC)."; exit 0; fi
  done
  if [ "$intento" -lt "$intentos" ]; then echo "No apareció tras $((vueltas / 2)) min: se pide otro build."; pedir; fi
done
echo "::error::Tras $intentos intentos el sitio sigue sin publicar $clave ($quiero). Revisa Cloudflare Pages > ncdatapredictor > Deployments (build fallido o colgado)."
exit 1
