#!/usr/bin/env python3
"""Descarga el kit inicial de Unbound Studio desde la API pública de Poly Haven.

Cada asset queda registrado con fuente, autor, licencia, URL, tamaño y triángulos
en runtime/assets/catalog.json. Solo se descargan assets CC0 y se valida su
presupuesto móvil antes de aceptarlos.

Uso: python3 fetch_polyhaven_kit.py [--outdir ruta]
"""
import argparse
import json
import os
import sys
import time
import urllib.request
from pathlib import Path

API = "https://api.polyhaven.com"
UA = {"User-Agent": "UnboundStudio/0.2 (kit inicial; API publica de Poly Haven)"}

# Presupuesto móvil de la primera versión (sección 8.5 de la especificación).
PRESUPUESTO = {
    "textura": {"triangulos": 0, "tamano_mb": 4.0, "resolucion_max": 1024},
    "cielo": {"triangulos": 0, "tamano_mb": 6.0, "resolucion_max": 1024},
    "modelo": {"triangulos": 12000, "tamano_mb": 8.0},
    "madera": {"triangulos": 12000, "tamano_mb": 8.0},
}

# id interno -> (id en Poly Haven, tipo)
TEXTURAS = {
    "suelo_hierba": "forest_ground_04",
    "suelo_tierra": "brown_mud_leaves_01",
    "suelo_roca": "rock_face_03",
    "corteza": "palm_tree_bark",
    "muro_piedra": "rock_wall_05",
    "muro_madera": "wood_plank_wall",
    "suelo_madera": "wood_planks",
    "hojas": "forest_leaves_04",
}
CIELOS = {
    "cielo_despejado": "kloofendal_43d_clear",
    "cielo_selva": "rainforest_trail",
}
MODELOS = {
    "helecho": "fern_02",
    "hacha": "wooden_axe",
}
# Modelos realistas del catálogo que NO caben en gama baja tal cual (evidencia para el informe).
CANDIDATOS_PESADOS = {
    "roca_grande": "boulder_01",
    "arbol_isla": "island_tree_02",
}


def obtener_json(url: str):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def descargar(url: str, destino: Path) -> int:
    destino.parent.mkdir(parents=True, exist_ok=True)
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=300) as r, open(destino, "wb") as f:
        while True:
            bloque = r.read(1 << 16)
            if not bloque:
                break
            f.write(bloque)
    return destino.stat().st_size


def contar_triangulos(gltf: dict) -> int:
    total = 0
    for malla in gltf.get("meshes", []):
        for p in malla.get("primitives", []):
            if "indices" in p:
                total += gltf["accessors"][p["indices"]]["count"] // 3
            elif "POSITION" in p.get("attributes", {}):
                total += gltf["accessors"][p["attributes"]["POSITION"]]["count"] // 3
    return total


def dim_textura(ruta: Path):
    try:
        from PIL import Image  # solo para validar la resolución

        with Image.open(ruta) as im:
            return list(im.size)
    except Exception:
        return None


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--outdir", default=str(Path(__file__).resolve().parents[1] / "runtime" / "assets"))
    args = ap.parse_args()
    raiz = Path(args.outdir)
    catalogo = raiz / "catalog.json"
    if catalogo.exists():
        with open(catalogo, encoding="utf-8") as f:
            cat = json.load(f)
    else:
        cat = {"version": 1, "assets": {}}
    assets = cat["assets"]
    rechazados = []

    def registrar(aid: str, tipo: str, origen: str, rutas: list, triangulos: int) -> None:
        info = obtener_json(f"{API}/info/{origen}")
        autores = list((info.get("authors") or {}).keys())
        tamano = sum(os.path.getsize(r) for r in rutas if r.exists())
        Pres = PRESUPUESTO[tipo]
        if triangulos > Pres["triangulos"] or tamano > Pres["tamano_mb"] * 1e6:
            rechazados.append({"id": aid, "fuente": "polyhaven", "origen": origen, "triangulos": triangulos,
                               "tamano_mb": round(tamano / 1e6, 2), "motivo": "supera el presupuesto móvil"})
            for r in rutas:
                if r.exists():
                    r.unlink()
            return
        assets[aid] = {
            "id": aid,
            "tipo": tipo,
            "fuente": "polyhaven",
            "origen": origen,
            "autor": ", ".join(autores) if autores else "Poly Haven",
            "licencia": "CC0",
            "url": f"https://polyhaven.com/a/{origen}",
            "ruta": [str(r.relative_to(raiz)).replace(os.sep, "/") for r in rutas],
            "tamano": tamano,
            "triangulos": triangulos,
            "etiquetas": info.get("tags", [])[:8],
            "estilo": "realista",
        }
        print(f"OK       {aid:16s} {tipo:8s} {triangulos:6d} tris {tamano / 1e6:5.2f} MB  {', '.join(autores)}")

    for aid, origen in TEXTURAS.items():
        if aid in assets:
            continue
        archivos = obtener_json(f"{API}/files/{origen}")
        rutas = []
        for mapa in ("Diffuse", "nor_gl"):
            url = archivos[mapa]["1k"]["jpg"]["url"]
            rutas.append(raiz / "textures" / Path(url).name)
            descargar(url, rutas[-1])
            time.sleep(0.2)
        registrar(aid, "textura", origen, rutas, 0)

    for aid, origen in CIELOS.items():
        if aid in assets:
            continue
        archivos = obtener_json(f"{API}/files/{origen}")
        url = archivos["hdri"]["1k"]["hdr"]["url"]
        ruta = raiz / "hdris" / Path(url).name
        descargar(url, ruta)
        registrar(aid, "cielo", origen, [ruta], 0)

    # Candidatos que se evalúan y quedan registrados como rechazados si superan el presupuesto.
    for aid, origen in list(MODELOS.items()) + list(CANDIDATOS_PESADOS.items()):
        if aid in assets or any(r.get("id") == aid for r in cat.get("rechazados", [])):
            continue
        info = obtener_json(f"{API}/info/{origen}")
        # Comprobación previa con los metadatos de la fuente: evita descargar lo que no cabe.
        if int(info.get("polycount") or 0) > PRESUPUESTO["modelo"]["triangulos"]:
            rechazados.append({
                "id": aid, "fuente": "polyhaven", "origen": origen,
                "triangulos": int(info.get("polycount") or 0), "tamano_mb": None,
                "motivo": "supera el presupuesto de triángulos para móvil",
            })
            print(f"RECHAZADO {aid}: {info.get('polycount')} tris (fuera del presupuesto móvil)")
            continue
        archivos = obtener_json(f"{API}/files/{origen}")["gltf"]["1k"]["gltf"]
        base = raiz / "models" / origen
        rutas = []
        gltf_ruta = base / Path(archivos["url"]).name
        descargar(archivos["url"], gltf_ruta)
        rutas.append(gltf_ruta)
        for rel, meta in archivos.get("include", {}).items():
            rutas.append(base / rel)
            if not rutas[-1].exists():
                descargar(meta["url"], rutas[-1])
        with open(gltf_ruta, encoding="utf-8") as f:
            gltf = json.load(f)
        registrar(aid, "modelo", origen, rutas, contar_triangulos(gltf))

    # Validación de resolución de texturas
    for aid, a in assets.items():
        if a["tipo"] == "textura":
            for rel in a["ruta"]:
                dim = dim_textura(raiz / rel)
                # "1k" en Poly Haven es el lado corto de la textura
                if dim and min(dim) > PRESUPUESTO["textura"]["resolucion_max"]:
                    print(f"AVISO    {aid}: {rel} supera 1k ({dim})")

    cat["rechazados"] = cat.get("rechazados", []) + rechazados
    raiz.mkdir(parents=True, exist_ok=True)
    with open(catalogo, "w", encoding="utf-8") as f:
        json.dump(cat, f, ensure_ascii=False, indent=2)
    for r in rechazados:
        print(f"RECHAZADO {r['id']}: {r['triangulos']} tris, {r['tamano_mb']} MB (fuera del presupuesto móvil)")
    total = sum(a["tamano"] for a in assets.values())
    print(f"Total: {len(assets)} assets, {total / 1e6:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
