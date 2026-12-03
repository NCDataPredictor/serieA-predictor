"""¿Hace falta correr la jornada ahora? (la acción "Jornada Serie A (nube)" lo pregunta cada 10 minutos).

Las corridas largas (cada 3 h) casi nunca caen en la hora entre que salen las alineaciones oficiales y el pitazo,
así que el aviso "Alineaciones confirmadas" no llegaba nunca. Cada 10 minutos esta revisión rápida dice si hay que
correr todo, mirando solo docs/<liga>/data/index.json (sin red):
  · un partido empieza en los próximos 75 minutos (o empezó hace menos de 10) y sus dos alineaciones aún no son
    oficiales en la web, o
  · ya pasó la hora de salida de los picks de una jornada (7 pm Bogotá de la víspera) y la web es de antes.
Escribe go=true/false en $GITHUB_OUTPUT (y lo imprime).
    python -m futbol.ventana [--liga serie-a]
"""
import argparse
import json
import os
from datetime import datetime, timedelta, timezone

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ANTES, DESPUES = timedelta(minutes=75), timedelta(minutes=10)


def _t(iso):
    return datetime.fromisoformat(iso.replace("Z", "+00:00")) if iso else None


def motivos(idx, ahora):
    out = []
    for p in idx.get("partidos", []):
        ko = _t(p.get("utc"))
        al = p.get("alineacion") or {}
        oficial = bool(al) and all(v == "oficial" for v in al.values())
        if ko and ko - ANTES <= ahora <= ko + DESPUES and not oficial:
            out.append(f"alineaciones de {p['id']} (empieza {p['utc']})")
    hecho = _t(idx.get("actualizado"))
    for j, sale in (idx.get("picks_salen") or {}).items():
        s = _t(sale)
        if s and s <= ahora and (hecho is None or hecho < s):
            out.append(f"picks de la jornada {j} (salen {sale}, web de {idx.get('actualizado')})")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--liga", default="serie-a")
    a = ap.parse_args()
    try:
        with open(os.path.join(RAIZ, "docs", a.liga, "data", "index.json"), encoding="utf-8") as fh:
            idx = json.load(fh)
    except (OSError, ValueError):
        idx = {}
    m = motivos(idx, datetime.now(timezone.utc)) if idx else ["sin index.json"]
    print("Correr: " + "; ".join(m) if m else "Nada que hacer ahora (ningún partido cerca de sus alineaciones)")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as fh:
            fh.write(f"go={'true' if m else 'false'}\n")


if __name__ == "__main__":
    main()
