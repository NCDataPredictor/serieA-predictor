"""
Sube la carpeta de datos de una liga al bucket de R2, de donde la lee la web sin gastar builds de Cloudflare Pages
(lib/datos_r2.js). Solo sube lo que cambió (compara el MD5 con el ETag de R2) y borra lo que ya no existe. index.json va
de último: cuando la portada cambia, los partidos que enlaza ya están. Es la versión general de auto/subir_r2.py de
nba-predictor; los otros repos de fútbol la descargan de aquí (scripts/publicar_datos.sh).

    python scripts/subir_r2.py CARPETA PREFIJO [--ensayo]     # p. ej. docs/serie-a/data serie-a/data/
    --ensayo: dice qué haría, sin tocar nada

Variables: R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET.
"""
import hashlib, os, sys
from concurrent.futures import ThreadPoolExecutor

TIPOS = {".json": "application/json; charset=utf-8", ".bin": "application/octet-stream"}
MAX_BORRAR = 0.2  # si habría que borrar más de esta parte de lo que hay en R2, algo anda mal: no se borra


def locales(carpeta):
    out = {}
    for d, _, fs in os.walk(carpeta):
        for f in fs:
            p = os.path.join(d, f)
            with open(p, "rb") as fh:
                out[os.path.relpath(p, carpeta).replace(os.sep, "/")] = (p, hashlib.md5(fh.read()).hexdigest())
    return out


def remotos(s3, bucket, prefijo):
    out = {}
    for page in s3.get_paginator("list_objects_v2").paginate(Bucket=bucket, Prefix=prefijo):
        for o in page.get("Contents", []):
            out[o["Key"][len(prefijo):]] = o["ETag"].strip('"')
    return out


def sincronizar(s3, bucket, carpeta, prefijo, ensayo=False):
    loc = locales(carpeta)
    if "index.json" not in loc:
        raise SystemExit(f"No está {carpeta}/index.json: no se toca R2.")
    rem = remotos(s3, bucket, prefijo)
    subir = sorted(k for k, (_, md5) in loc.items() if rem.get(k) != md5)
    sobra = sorted(set(rem) - set(loc))
    print(f"{prefijo}: {len(loc)} archivos, {len(rem)} en R2: {len(subir)} por subir, {len(sobra)} por borrar")
    if ensayo:
        return subir, sobra

    def put(k):
        with open(loc[k][0], "rb") as f:
            s3.put_object(Bucket=bucket, Key=prefijo + k, Body=f.read(),
                          ContentType=TIPOS.get(os.path.splitext(k)[1], "application/octet-stream"))

    with ThreadPoolExecutor(16) as ex:
        list(ex.map(put, [k for k in subir if k != "index.json"]))
    if "index.json" in subir:
        put("index.json")
    if len(sobra) > max(20, MAX_BORRAR * len(rem)):
        print(f"::warning::{len(sobra)} archivos sobran en R2: son demasiados, no se borran.")
    else:
        for k in sobra:
            s3.delete_object(Bucket=bucket, Key=prefijo + k)
    return subir, sobra


def main():
    args = [a for a in sys.argv[1:] if a != "--ensayo"]
    if len(args) != 2 or not args[1].endswith("/data/"):
        raise SystemExit("Uso: subir_r2.py CARPETA PREFIJO [--ensayo]   (el prefijo termina en /data/)")
    import boto3
    s3 = boto3.client("s3", endpoint_url=f"https://{os.environ['R2_ACCOUNT_ID']}.r2.cloudflarestorage.com",
                      aws_access_key_id=os.environ["R2_ACCESS_KEY_ID"],
                      aws_secret_access_key=os.environ["R2_SECRET_ACCESS_KEY"], region_name="auto")
    sincronizar(s3, os.environ["R2_BUCKET"], args[0], args[1], "--ensayo" in sys.argv)


if __name__ == "__main__":
    main()
