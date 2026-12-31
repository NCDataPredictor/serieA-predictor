"""Bajas tomadas de la prensa (30-dic-2026, pedido de Nicolas), para las ligas sin una API de lesiones.

FotMob responde 401 desde el 2-dic y ESPN no publica lesiones de fútbol. La tarea diaria de Claude lee las listas de
lesionados y sancionados y las deja en futbol/<liga>/bajas_prensa.json:
  {"actualizado": "2026-12-30T15:00:00Z", "fuentes": ["https://…"],
   "equipos": {"INT": [{"nombre": "Federico Dimarco", "motivo": "lesion", "p_juega": 0, "regreso": null}]}}
motivo: lesion | sancion. p_juega: 0 (fuera) a 1; 0.5 = en duda.

CADUCA_DIAS: una lista más vieja no se usa (decisión de Nicolas del 3-dic: mejor sin bajas que con viejas).

    python -m futbol.datos.bajas_prensa serie_a    # valida el archivo y dice qué nombres no reconoce el modelo
"""
import glob
import json
import os
import sys
from datetime import datetime, timedelta, timezone

RAIZ = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CADUCA_DIAS = 3
MOTIVOS = {"lesion", "sancion"}


def bajas(liga, plant=None, ahora=None):
    """{código: [{jugador, nombre, motivo, regreso, p_juega}]}; {} si la lista caducó; None si la liga no tiene lista."""
    f = os.path.join(RAIZ, "futbol", liga, "bajas_prensa.json")
    if not os.path.exists(f):
        return None
    with open(f, encoding="utf-8") as fh:
        d = json.load(fh)
    act = datetime.fromisoformat(d["actualizado"].replace("Z", "+00:00"))
    if (ahora or datetime.now(timezone.utc)) - act > timedelta(days=CADUCA_DIAS):
        print(f"::warning::bajas de prensa de {liga} caducadas ({d['actualizado']}): los partidos van sin bajas")
        return {}
    out = {}
    for t, js in d["equipos"].items():
        for j in js:
            p = float(j.get("p_juega", 0))
            if j["motivo"] not in MOTIVOS or not 0 <= p <= 1:
                raise ValueError(f"baja mal escrita: {t} {j}")
            if p >= 1:
                continue
            fm = plant and plant.buscar(t, j["nombre"])
            out.setdefault(t, []).append({"jugador": fm[0] if fm else f"{t}-prensa-{j['nombre']}",
                                          "nombre": fm[1] if fm else j["nombre"], "motivo": j["motivo"],
                                          "regreso": j.get("regreso"), "p_juega": round(p, 2)})
    return out


def main():
    from futbol.datos import espn
    liga = sys.argv[1]
    hist = []
    for f in glob.glob(os.path.join(RAIZ, "futbol", liga, "historico", "*.json")):
        if not os.path.basename(f).startswith(("ejemplo_", "espn_")):
            d = espn._cargar(f, [])
            hist.extend(d if isinstance(d, list) else [d])
    plant = espn.Plantillas(hist)
    b = bajas(liga, plant) or {}
    malos = [t for t in b if t not in plant.eq]
    for t, js in sorted(b.items()):
        print(t, "; ".join(f'{j["nombre"]} ({j["motivo"]}, {j["p_juega"]:.0%}{", SIN EMPAREJAR" if "-prensa-" in j["jugador"] else ""})' for j in js))
    print(sum(len(v) for v in b.values()), "bajas en", len(b), "equipos")
    if malos:
        sys.exit(f"equipos desconocidos: {malos}")


if __name__ == "__main__":
    main()
