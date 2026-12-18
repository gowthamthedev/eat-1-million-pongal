"""Make the kitchen-utensil tool meshes (Dec 8) as .glb files to upload as Roblox mesh assets.

Each tool is one solid-colour mesh (the game sets its Color and Material). The round shapes are
lathed from a 2D profile; the spoon handle and the kadai's loop handles are swept along paths.

  Spoon  - long steel serving spoon: deep oval bowl, flat handle that rises and widens.
  Kadai  - shallow iron kadai with a rolled rim and two loop handles.
  Anda   - brass anda: flat base, round belly, narrow neck, flared rolled lip, open mouth.
  Cooker - pressure cooker body and lid in one closed shape (handles, weight: game parts).

Writes art/tools/<Name>.glb and art/tools/tools.json: for each mesh its bounding-box size and named
points (grip, load...) relative to the bounding-box centre, which is where Roblox puts the
MeshPart's origin.

Usage: python3 tools/make_tool_meshes.py   (needs NumPy)
"""
import json
import math
import os
import struct

import numpy as np

OUT = "art/tools"
SEG = 48  # around the lathe


class Mesh:
    def __init__(self):
        self.v, self.t = [], []

    def grid(self, pts, closed_u):
        """pts[i][j]: rows i along the surface, columns j around (closed_u wraps columns)."""
        rows, cols = len(pts), len(pts[0])
        base = len(self.v)
        for row in pts:
            self.v.extend(row)
        cu = cols if closed_u else cols - 1
        for i in range(rows - 1):
            for j in range(cu):
                j2 = (j + 1) % cols
                a, b = base + i * cols + j, base + i * cols + j2
                c, d = base + (i + 1) * cols + j, base + (i + 1) * cols + j2
                self.t += [(a, c, b), (b, c, d)]

    def lathe(self, profile, seg=SEG):
        """profile: (r, y) points; rotated round the Y axis."""
        pts = []
        for r, y in profile:
            pts.append([(r * math.cos(2 * math.pi * k / seg), y, r * math.sin(2 * math.pi * k / seg)) for k in range(seg)])
        self.grid(pts, True)

    def tube(self, path, radius, seg=14):
        """Sweep a circle along a polyline path (list of xyz), capped at both ends."""
        P = np.array(path, float)
        rings = []
        up = np.array([0, 1.0, 0])
        for i in range(len(P)):
            tng = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]
            tng /= np.linalg.norm(tng)
            ref = up if abs(np.dot(tng, up)) < 0.9 else np.array([1.0, 0, 0])
            n1 = np.cross(tng, ref)
            n1 /= np.linalg.norm(n1)
            n2 = np.cross(tng, n1)
            rings.append([tuple(P[i] + radius * (math.cos(2 * math.pi * k / seg) * n1 + math.sin(2 * math.pi * k / seg) * n2)) for k in range(seg)])
        self.grid(rings, True)
        for end, flip in ((0, True), (len(P) - 1, False)):
            c = len(self.v)
            self.v.append(tuple(P[end]))
            ring0 = c + 1
            self.v.extend(rings[end])
            for k in range(seg):
                a, b = ring0 + k, ring0 + (k + 1) % seg
                self.t.append((c, b, a) if flip else (c, a, b))

    def arrays(self):
        V = np.array(self.v, float)
        T = np.array(self.t, int)
        # Pieces are closed and oriented outward (see merged); normals are smoothed per piece.
        N = np.zeros_like(V)
        fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        for k in range(3):
            np.add.at(N, T[:, k], fn)
        N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
        return V, N, T


def oriented(mesh):
    """Flip a closed piece's triangles if they face inward (negative signed volume)."""
    V = np.array(mesh.v, float)
    T = np.array(mesh.t, int)
    vol = np.einsum("ij,ij->i", V[T[:, 0]], np.cross(V[T[:, 1]], V[T[:, 2]])).sum()
    if vol < 0:
        mesh.t = [(a, c, b) for a, b, c in mesh.t]
    return mesh


def merged(*pieces):
    out = Mesh()
    for piece in pieces:
        oriented(piece)
        off = len(out.v)
        out.v += piece.v
        out.t += [(a + off, b + off, c + off) for a, b, c in piece.t]
    return out


def write_glb(path, V, N, T):
    pos = V.astype("<f4").tobytes()
    nor = N.astype("<f4").tobytes()
    uv = np.zeros((len(V), 2), "<f4").tobytes()
    ind = T.astype("<u4").ravel().tobytes()

    def pad4(b, fill=b"\x00"):
        return b + fill * ((4 - len(b) % 4) % 4)

    views, blob = [], b""
    for chunk, target in ((pos, 34962), (nor, 34962), (uv, 34962), (ind, 34963)):
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(chunk), "target": target})
        blob += pad4(chunk)
    n = len(V)
    gltf = {
        "asset": {"version": "2.0", "generator": "pongal make_tool_meshes"},
        "scene": 0, "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": os.path.basename(path)[:-4]}],
        "meshes": [{"name": os.path.basename(path)[:-4], "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
        "buffers": [{"byteLength": len(blob)}],
        "bufferViews": views,
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": n, "type": "VEC3", "min": V.min(0).tolist(), "max": V.max(0).tolist()},
            {"bufferView": 1, "componentType": 5126, "count": n, "type": "VEC3"},
            {"bufferView": 2, "componentType": 5126, "count": n, "type": "VEC2"},
            {"bufferView": 3, "componentType": 5125, "count": T.size, "type": "SCALAR"},
        ],
    }
    js = pad4(json.dumps(gltf).encode(), b" ")
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(blob), 0x004E4942) + blob
    open(path, "wb").write(out)


def spoon():
    m = Mesh()
    a, b, c, th = 0.8, 0.55, 0.32, 0.05
    # Bowl: outer then inner ellipsoid shell, joined at the rim (y = 0). Rows run from the bottom
    # of the outside up to the rim and back down the inside.
    rows = []
    phis = np.linspace(0.02, math.pi / 2, 14)
    for phi in phis:
        rows.append([(a * math.sin(phi) * math.cos(t), -c * math.cos(phi), b * math.sin(phi) * math.sin(t)) for t in np.linspace(0, 2 * math.pi, SEG, endpoint=False)])
    for phi in phis[::-1]:
        rows.append([((a - th) * math.sin(phi) * math.cos(t), -(c - th) * math.cos(phi) + 0.0, (b - th) * math.sin(phi) * math.sin(t)) for t in np.linspace(0, 2 * math.pi, SEG, endpoint=False)])
    m.grid(rows, True)
    # Handle: a flat strip from the bowl's -X rim, rising gently and widening to a rounded end.
    hm = Mesh()
    xs = np.linspace(-0.62, -3.5, 26)
    secs = []
    for x in xs:
        s = (-0.62 - x) / 2.88
        y = 0.02 + 0.32 * s ** 1.4
        w = 0.11 + 0.11 * s + (0.05 * math.sin(min(1, (s - 0.75) / 0.25) * math.pi / 2) if s > 0.75 else 0)
        if s > 0.93:  # round the end
            w *= math.sqrt(max(0.05, 1 - ((s - 0.93) / 0.07) ** 2))
        t = 0.035
        secs.append([(x, y + t, -w), (x, y + t, w), (x, y - t, w), (x, y - t, -w)])
    hm.grid(secs, True)
    for end, flip in ((0, True), (len(secs) - 1, False)):
        q = secs[end]
        base = len(hm.v)
        hm.v.extend(q)
        tris = [(0, 1, 2), (0, 2, 3)]
        for t0, t1, t2 in tris:
            hm.t.append((base + t0, base + t2, base + t1) if flip else (base + t0, base + t1, base + t2))
    return merged(m, hm), {"grip": (-2.9, 0.33, 0.0), "load": (0.0, -0.08, 0.0), "tip": (0.8, 0.0, 0.0)}


def kadai():
    m = Mesh()
    R, d, wall = 2.2, 0.85, 0.07
    S = (R * R + d * d) / (2 * d)

    def y_out(r):
        return -d + (S - math.sqrt(S * S - r * r))

    prof = [(r, y_out(r)) for r in np.linspace(0.0, R, 18)]
    # Rolled rim: a bead over the top from outside to inside.
    cx, cy, rr = R - wall / 2, 0.02, 0.09
    for ang in np.linspace(-0.3, math.pi + 0.3, 9):
        prof.append((cx + rr * math.cos(ang), cy + rr * math.sin(ang)))
    prof += [(r, y_out(r) + wall) for r in np.linspace(R - wall, 0.0, 18)]
    prof[0] = (0.0, prof[0][1])
    m.lathe(prof)
    pieces = [m]
    # Loop handles on +X and -X.
    for sgn in (1, -1):
        path = []
        for t in np.linspace(0, math.pi, 16):
            L, W = 0.5, 0.34
            path.append((sgn * (R - 0.05 + L * math.sin(t) * math.cos(math.radians(25))), 0.02 + L * math.sin(t) * math.sin(math.radians(25)), W * math.cos(t)))
        h = Mesh()
        h.tube(path, 0.07)
        pieces.append(h)
    return merged(*pieces), {"grip": (R + 0.42, 0.22, 0.0), "grip2": (-R - 0.42, 0.22, 0.0), "load": (0.0, -d + 0.35, 0.0)}


def anda():
    m = Mesh()
    outer = [(0.0, 0.0), (0.55, 0.0), (0.72, 0.03), (0.86, 0.12)]
    for y in np.linspace(0.2, 1.2, 14):
        # round belly peaking at y = 0.55, narrowing to the neck
        bulge = 1.12 - 0.42 * ((y - 0.55) / 0.65) ** 2 if y > 0.55 else 1.12 - 0.5 * ((0.55 - y) / 0.55) ** 2
        outer.append((bulge, y))
    outer += [(0.78, 1.3), (0.8, 1.38), (0.9, 1.46)]
    # Rolled lip
    cx, cy, rr = 0.9, 1.5, 0.05
    lip = [(cx + rr * math.cos(a), cy + rr * math.sin(a)) for a in np.linspace(-math.pi / 2, math.pi * 1.1, 8)]
    inner = [(max(0.0, r - 0.05), y + (0.05 if y < 0.1 else 0)) for r, y in outer[::-1]]
    prof = outer + lip + inner
    m.lathe(prof)
    return merged(m), {"grip": (1.1, 0.62, 0.0), "grip2": (-1.1, 0.62, 0.0), "load": (0.0, 1.32, 0.0)}


def cooker():
    m = Mesh()
    prof = [(0.0, 0.0), (0.9, 0.0), (0.97, 0.03), (1.0, 0.1)]
    prof += [(1.0, y) for y in np.linspace(0.2, 1.1, 6)]
    prof += [(1.02, 1.14), (1.08, 1.17), (1.08, 1.24), (1.0, 1.27), (0.97, 1.3)]
    for a in np.linspace(0.15, 1.0, 7):  # domed lid
        prof.append((0.97 * math.cos(a * 1.25), 1.3 + 0.22 * math.sin(a * math.pi / 2)))
    prof += [(0.13, 1.53), (0.13, 1.72), (0.09, 1.76), (0.0, 1.76)]
    m.lathe(prof)
    return merged(m), {"handle": (1.0, 1.12, 0.0), "lidHandle": (1.0, 1.32, 0.0), "vent": (0.0, 1.76, 0.0)}


def main():
    os.makedirs(OUT, exist_ok=True)
    info = {}
    for name, fn in (("Spoon", spoon), ("Kadai", kadai), ("Anda", anda), ("Cooker", cooker)):
        mesh, points = fn()
        V, N, T = mesh.arrays()
        lo, hi = V.min(0), V.max(0)
        centre = (lo + hi) / 2
        write_glb(f"{OUT}/{name}.glb", V, N, T)
        info[name] = {
            "size": (hi - lo).round(4).tolist(),
            "points": {k: (np.array(p) - centre).round(4).tolist() for k, p in points.items()},
            "tris": int(len(T)),
        }
        print(name, info[name])
    json.dump(info, open(f"{OUT}/tools.json", "w"), indent=1)


if __name__ == "__main__":
    main()
