"""Export the topping meshes in art/toppings/meshes.json as .glb files (one mesh each) so they can
be uploaded as normal Roblox mesh assets. Textures are applied in game (MeshPart.TextureID).

Usage: python3 tools/export_topping_glb.py   (no dependencies)
"""
import json
import struct

data = json.load(open("art/toppings/meshes.json"))


def pad4(b, fill=b"\x00"):
    return b + fill * ((4 - len(b) % 4) % 4)


for name, m in data.items():
    v, n, uv = m["verts"], m["normals"], m["uvs"]
    idx = [i - 1 for i in m["tris"]]
    count = len(v) // 3
    pos = struct.pack(f"<{len(v)}f", *v)
    nor = struct.pack(f"<{len(n)}f", *n)
    tex = struct.pack(f"<{len(uv)}f", *uv)
    ind = struct.pack(f"<{len(idx)}I", *idx)
    views, blob = [], b""
    for chunk, target in ((pos, 34962), (nor, 34962), (tex, 34962), (ind, 34963)):
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(chunk), "target": target})
        blob = pad4(blob + chunk)
    xs, ys, zs = v[0::3], v[1::3], v[2::3]
    gltf = {
        "asset": {"version": "2.0", "generator": "pongal export_topping_glb.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": name}],
        "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": count, "type": "VEC3",
             "min": [min(xs), min(ys), min(zs)], "max": [max(xs), max(ys), max(zs)]},
            {"bufferView": 1, "componentType": 5126, "count": count, "type": "VEC3"},
            {"bufferView": 2, "componentType": 5126, "count": count, "type": "VEC2"},
            {"bufferView": 3, "componentType": 5125, "count": len(idx), "type": "SCALAR"},
        ],
        "bufferViews": views,
        "buffers": [{"byteLength": len(blob)}],
    }
    js = pad4(json.dumps(gltf).encode(), b" ")
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + blob
    open(f"art/toppings/{name}.glb", "wb").write(out)
    print(name, len(out), "bytes")
