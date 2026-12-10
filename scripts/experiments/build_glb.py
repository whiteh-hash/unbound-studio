#!/usr/bin/env python3
"""Genera un GLB mínimo (caja con UVs y una textura JPG incrustada) sin dependencias externas.

Uso: python3 build_glb.py salida.glb textura.jpg
Sirve para probar GLTFDocument en tiempo de ejecución sin depender de modelos grandes.
"""
import json
import struct
import sys


def build(out_path: str, texture_path: str, tamaño: float = 1.0, material_estándar: bool = True) -> None:
    h = tamaño / 2.0
    # 6 caras, 4 vértices por cara (normal por cara, UV completa)
    normales = [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]
    tangentes = [(0, 0, -1), (0, 0, 1), (1, 0, 0), (1, 0, 0), (1, 0, 0), (-1, 0, 0)]
    bitangentes = [(0, 1, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1), (0, 1, 0), (0, 1, 0)]
    posiciones, norm, uvs, indices = [], [], [], []
    for i in range(6):
        n = normales[i]
        t = tangentes[i]
        b = bitangentes[i]
        base = len(posiciones)
        for (su, sv) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            p = [n[k] * h + t[k] * su * h + b[k] * sv * h for k in range(3)]
            posiciones.append(p)
            norm.append(n)
            uvs.append(((su + 1) / 2, (sv + 1) / 2))
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]

    buf_pos = struct.pack("<%df" % (len(posiciones) * 3), *[c for p in posiciones for c in p])
    buf_nor = struct.pack("<%df" % (len(norm) * 3), *[c for p in norm for c in p])
    buf_uv = struct.pack("<%df" % (len(uvs) * 2), *[c for p in uvs for c in p])
    buf_idx = struct.pack("<%dH" % len(indices), *indices)
    with open(texture_path, "rb") as f:
        tex = f.read()

    # bufferViews alineados a 4 bytes
    vistas, blob = [], b""

    def alinear(dato: bytes, destino: int) -> None:
        nonlocal blob
        while len(blob) % 4:
            blob += b"\x00"
        vistas.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(dato), "target": destino})
        blob += dato

    alinear(buf_pos, 34962)
    alinear(buf_nor, 34962)
    alinear(buf_uv, 34962)
    alinear(buf_idx, 34963)
    alinear(tex, 0)
    # el chunk BIN debe tener longitud múltiplo de 4
    while len(blob) % 4:
        blob += b"\x00"

    gltf = {
        "asset": {"version": "2.0", "generator": "Unbound Studio build_glb.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0}],
        "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
        "materials": [{"name": "material_caja", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.8}}],
        "textures": [{"sampler": 0, "source": 0}],
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}],
        "images": [{"bufferView": 4, "mimeType": "image/jpeg"}],
        "buffers": [{"byteLength": len(blob)}],
        "bufferViews": vistas,
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(posiciones), "type": "VEC3",
             "min": [min(p[k] for p in posiciones) for k in range(3)], "max": [max(p[k] for p in posiciones) for k in range(3)]},
            {"bufferView": 1, "componentType": 5126, "count": len(norm), "type": "VEC3"},
            {"bufferView": 2, "componentType": 5126, "count": len(uvs), "type": "VEC2"},
            {"bufferView": 3, "componentType": 5123, "count": len(indices), "type": "SCALAR"},
        ],
    }
    if not material_estándar:
        del gltf["meshes"][0]["primitives"][0]["material"]
        del gltf["materials"]

    jbin = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(jbin) % 4:
        jbin += b" "
    total = 12 + 8 + len(jbin) + 8 + len(blob)
    with open(out_path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(jbin), 0x4E4F534A))
        f.write(jbin)
        f.write(struct.pack("<II", len(blob), 0x004E4942))
        f.write(blob)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    build(sys.argv[1], sys.argv[2])
