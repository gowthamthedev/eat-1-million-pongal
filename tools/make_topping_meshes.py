"""Turn photos of single toppings (cashew, raisin, cardamom on white) into small 3D meshes.

Each photo's object is cut out, its outline is "inflated" into a rounded body (round in
cross-section, thickest in the middle, meeting at the silhouette), and the photo is mapped
straight onto the top. The topping lies flat on the pongal with the photographed side up, so it
looks exactly like the photo from above and has real thickness from the side.

Usage: python3 tools/make_topping_meshes.py <out_dir>   (needs Pillow and NumPy)
Writes <out_dir>/<name>_tex.png (upload these as images) and <out_dir>/meshes.json, which
tools/export_topping_glb.py turns into <name>.glb files to upload as mesh assets. The asset ids
go in the MESHES table in src/client/PongalGarnish.luau.
"""
import json
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = "/Volumes/SSD/pongal/art/codex2"
# name: (photo, thickness as a share of the half-width, back side flattening, grid samples on the long side)
TOPPINGS = {
    "Cashew": (f"{ROOT}/cashew_ref.png", 0.85, 0.8, 40),
    "Raisin": (f"{ROOT}/raisin_ref.png", 0.55, 0.6, 30),
    "Cardamom": (f"{ROOT}/cardamom_ref.png", 0.9, 0.9, 34),
}
TEX_LONG = 512  # texture pixels on the long side


def object_mask(rgb):
    """True where the object is. Background = near-white and unsaturated; holes (glints) filled."""
    mx, mn = rgb.max(-1), rgb.min(-1)
    bg = (mn > 232) & (mx - mn < 22)
    # Flood the background in from the border; anything it can't reach is object (incl. glints).
    h, w = bg.shape
    reach = np.zeros_like(bg)
    reach[0, :], reach[-1, :], reach[:, 0], reach[:, -1] = bg[0, :], bg[-1, :], bg[:, 0], bg[:, -1]
    while True:
        grown = reach.copy()
        grown[1:, :] |= reach[:-1, :]
        grown[:-1, :] |= reach[1:, :]
        grown[:, 1:] |= reach[:, :-1]
        grown[:, :-1] |= reach[:, 1:]
        grown &= bg
        if (grown == reach).all():
            break
        reach = grown
    mask = ~reach
    # Smooth the outline a little (open then close).
    im = Image.fromarray(mask.astype(np.uint8) * 255)
    im = im.filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5))
    return np.asarray(im) > 127


def blur(a, r):
    """Approximate Gaussian blur of a float array (3 box passes, edges clamped)."""
    r = max(1, int(r))
    for _ in range(3):
        for axis in (0, 1):
            pad = [(0, 0)] * a.ndim
            pad[axis] = (r + 1, r)
            c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis)
            hi = np.take(c, np.arange(2 * r + 1, c.shape[axis]), axis=axis)
            lo = np.take(c, np.arange(0, c.shape[axis] - 2 * r - 1), axis=axis)
            a = (hi - lo) / (2 * r + 1)
    return a


def bleed(rgb, mask):
    """Spread the object's edge colours outward into the background (grow ring by ring), so the
    texels around the outline are object-coloured, never white."""
    col = rgb.astype(np.float32) * mask[..., None]
    known = mask.astype(np.float32)
    for _ in range(48):
        acc = np.zeros_like(col)
        cnt = np.zeros_like(known)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            acc += np.roll(col * known[..., None], (dy, dx), (0, 1))
            cnt += np.roll(known, (dy, dx), (0, 1))
        grow = (known == 0) & (cnt > 0)
        if not grow.any():
            break
        col[grow] = acc[grow] / cnt[grow][:, None]
        known[grow] = 1
    return np.clip(col, 0, 255).astype(np.uint8)


def build(name, photo, thick, back, samples, out_dir):
    src = Image.open(photo).convert("RGB")
    scale = 768 / max(src.size)
    src = src.resize((round(src.size[0] * scale), round(src.size[1] * scale)), Image.LANCZOS)
    rgb = np.asarray(src)
    mask = object_mask(rgb)
    ys, xs = np.nonzero(mask)
    pad = int(0.03 * max(mask.shape))
    x0, x1 = max(0, xs.min() - pad), min(mask.shape[1], xs.max() + pad + 1)
    y0, y1 = max(0, ys.min() - pad), min(mask.shape[0], ys.max() + pad + 1)
    rgb, mask = rgb[y0:y1, x0:x1], mask[y0:y1, x0:x1]
    H, W = mask.shape

    core = np.asarray(Image.fromarray(mask.astype(np.uint8) * 255).filter(ImageFilter.MinFilter(7))) > 127
    tex = Image.fromarray(bleed(rgb, core))
    ts = TEX_LONG / max(W, H)
    tex.resize((max(8, round(W * ts)), max(8, round(H * ts))), Image.LANCZOS).save(f"{out_dir}/{name}_tex.png")

    # Sample grid over the crop.
    long_side = max(W, H)
    nx = max(4, round(samples * W / long_side))
    ny = max(4, round(samples * H / long_side))
    gx = (np.arange(nx) + 0.5) / nx * W
    gy = (np.arange(ny) + 0.5) / ny * H
    inside = mask[gy.astype(int)[:, None], gx.astype(int)[None, :]]  # [ny, nx]

    # Distance from each sample to the outline, in pixels.
    edge = mask & ~(np.roll(mask, 1, 0) & np.roll(mask, -1, 0) & np.roll(mask, 1, 1) & np.roll(mask, -1, 1))
    ey, ex = np.nonzero(edge)
    step = max(1, len(ex) // 1500)
    ex, ey = ex[::step].astype(np.float32), ey[::step].astype(np.float32)
    PX, PY = np.meshgrid(gx, gy)
    d = np.sqrt((PX[..., None] - ex) ** 2 + (PY[..., None] - ey) ** 2).min(-1)
    D = d[inside].max()

    # Samples on the silhouette: inside, with a 4-neighbour outside. Front and back meet there.
    pad_in = np.pad(inside, 1)
    rim = inside & ~(pad_in[:-2, 1:-1] & pad_in[2:, 1:-1] & pad_in[1:-1, :-2] & pad_in[1:-1, 2:])
    t = np.clip(d / D, 0, 1)
    height = thick * D * np.sqrt(1 - (1 - t) ** 2)
    height[rim] = 0

    verts, uvs, tris = [], [], []
    top = -np.ones((ny, nx), int)
    bot = -np.ones((ny, nx), int)
    for j in range(ny):
        for i in range(nx):
            if not inside[j, i]:
                continue
            u, v = gx[i] / W, gy[j] / H
            # Mesh space: X = image x, Z = image y, Y = up (pixels, normalised below).
            top[j, i] = len(verts)
            verts.append([gx[i], height[j, i], gy[j]])
            uvs.append([u, v])
            if rim[j, i]:
                bot[j, i] = top[j, i]
            else:
                bot[j, i] = len(verts)
                verts.append([gx[i], -height[j, i] * back, gy[j]])
                uvs.append([u, v])
    V = np.array(verts, np.float64)

    def add(a, b, c, up):
        n = np.cross(V[b] - V[a], V[c] - V[a])
        if (n[1] > 0) != up:
            b, c = c, b
        tris.append([a, b, c])

    for j in range(ny - 1):
        for i in range(nx - 1):
            q = [(j, i), (j, i + 1), (j + 1, i + 1), (j + 1, i)]
            if not all(inside[p] for p in q):
                # Corner cells: keep any 3 inside corners as one triangle, so the outline isn't jagged.
                ins = [p for p in q if inside[p]]
                if len(ins) == 3:
                    add(*[top[p] for p in ins], True)
                    add(*[bot[p] for p in ins], False)
                continue
            a, b, c, e = (top[p] for p in q)
            add(a, b, c, True)
            add(a, c, e, True)
            a, b, c, e = (bot[p] for p in q)
            add(a, b, c, False)
            add(a, c, e, False)

    # Normalise: centre the bounding box on the origin, long side = 1.
    lo, hi = V.min(0), V.max(0)
    V = (V - (lo + hi) / 2) / (hi - lo).max()
    N = np.zeros_like(V)
    T = np.array(tris)
    fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    for k in range(3):
        np.add.at(N, T[:, k], fn)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    size = (V.max(0) - V.min(0)).tolist()
    print(f"{name}: {len(V)} verts, {len(T)} tris, bbox {np.round(size, 3).tolist()}")
    return {
        "size": size,
        "verts": np.round(V, 4).ravel().tolist(),
        "normals": np.round(N, 3).ravel().tolist(),
        "uvs": np.round(np.array(uvs), 4).ravel().tolist(),
        "tris": (T + 1).ravel().tolist(),  # 1-based for Luau
    }


if __name__ == "__main__":
    out = sys.argv[1]
    data = {name: build(name, *spec, out) for name, spec in TOPPINGS.items()}
    with open(f"{out}/meshes.json", "w") as f:
        json.dump(data, f)
