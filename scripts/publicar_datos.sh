#!/usr/bin/env bash
# Sube los datos de una liga de fútbol a R2 (la web los lee de ahí, sin build de Cloudflare Pages), con 3 intentos.
# Lo usan las acciones Jornada, Recuento y "Datos a R2" de los tres repos de fútbol; Premier y Champions lo descargan
# de este repo (público), igual que verificar_publicacion.sh. Las rutinas lo corren justo después del push y ANTES de
# los avisos: lo que se hace con el token de Actions no siempre dispara otras acciones.
#
# Uso (dentro del checkout del repo):   bash publicar_datos.sh LIGA [--comprobar]
#   LIGA: serie-a | premier | champions   (docs/LIGA/data -> LIGA/data/ en R2)
#   --comprobar: además mira que el sitio entregue index.json desde R2 (cabecera x-datos) e igual al de este checkout
# Variables: R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET. Sin claves avisa y no sube nada.
set -uo pipefail
liga=$1; carpeta="docs/$liga/data"
aqui=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
if [ -z "${R2_ACCESS_KEY_ID:-}" ]; then echo "::warning::Sin claves de R2: los datos no se subieron."; exit 0; fi
subir="$aqui/subir_r2.py"
for i in 1 2 3; do
  if { [ -f "$subir" ] || curl -fsSL --retry 3 -o "$subir" https://raw.githubusercontent.com/NCDataPredictor/serieA-predictor/main/scripts/subir_r2.py; } &&
     pip install -q boto3==1.45.6 && python "$subir" "$carpeta" "$liga/data/"; then
    echo "Datos en R2: ya se ven en la web."; break
  fi
  [ "$i" = 3 ] && { echo "::error::Los datos quedaron en main pero no en R2: la web sigue con los anteriores. Correr la acción \"Datos a R2\"."; exit 1; }
  sleep $((i * 10))
done
if [ "${2:-}" = --comprobar ]; then
  h=$(mktemp); f=$(mktemp)
  curl -fsS --compressed --retry 3 -D "$h" -o "$f" "${SITIO:-https://ncdatapredictor.pages.dev}/$liga/data/index.json?t=$(date +%s)"
  de=$(tr -d '\r' < "$h" | awk -F': ' 'tolower($1)=="x-datos"{print $2}')
  igual=no; cmp -s "$f" "$carpeta/index.json" && igual=si
  echo "index.json: origen=${de:-build} igual a main=$igual"
  [ "$de" = r2 ] && [ "$igual" = si ] || echo "::warning::El sitio no está entregando los datos de R2 (¿falta el enlace DATOS o el build?)."
fi
