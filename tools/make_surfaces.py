"""Procedural PBR surfaces and alpha-masked decals for the house and village.

Usage: python3 tools/make_surfaces.py [out_dir]    (needs NumPy and Pillow; default out_dir art/surfaces)

Everything is drawn from noise and simple shapes in code (no photos), and every material tile wraps
seamlessly. Each material writes <name>_color/_normal/_roughness.png (+ _metalness, _emissive).
Roblox multiplies a MaterialVariant's colour map by the part's Color, so:
  - "tinted" materials (plaster, peeling paint, teak, earth) are near-neutral, and the part colours
    the map already uses (ochre walls, blue village houses, dark teak) still show through;
  - "baked" materials (red-oxide floor, clay roof tiles, grass, brass, embers) carry their own colour,
    with per-tile colour variation, and SurfaceDetail sets those parts to white.
Decals (decals/*.png) are RGBA with alpha masks and carry true colour, since decals aren't tinted:
peeling-paint reveals, grime, cracks, rain streaks, ground splat patches, caustics, and painted
"interior" rooms for the windows.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 1024
OUT = sys.argv[1] if len(sys.argv) > 1 else "art/surfaces"
DEC = os.path.join(OUT, "decals")
os.makedirs(DEC, exist_ok=True)


# ---------------------------------------------------------------- helpers
def noise(seed, sigma, n=N, aniso=(1.0, 1.0)):
    """Periodic Gaussian-filtered white noise, zero mean, unit std. aniso stretches (x, y)."""
    r = np.random.default_rng(seed)
    w = r.standard_normal((n, n))
    fy = np.fft.fftfreq(n)[:, None] * aniso[1]
    fx = np.fft.fftfreq(n)[None, :] * aniso[0]
    g = np.exp(-2 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    a = np.real(np.fft.ifft2(np.fft.fft2(w) * g))
    return (a - a.mean()) / (a.std() + 1e-9)


def fbm(seed, sigmas, weights, n=N, aniso=(1.0, 1.0)):
    a = sum(w * noise(seed + i * 7, s, n, aniso) for i, (s, w) in enumerate(zip(sigmas, weights)))
    return (a - a.mean()) / (a.std() + 1e-9)


def blur(a, sigma):
    n0, n1 = a.shape
    fy = np.fft.fftfreq(n0)[:, None]
    fx = np.fft.fftfreq(n1)[None, :]
    g = np.exp(-2 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def normal_map(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    n = np.stack([-dx, dy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def save(a, path):
    a = np.clip(a, 0, 1)
    mode = "L" if a.ndim == 2 else ("RGB" if a.shape[2] == 3 else "RGBA")
    Image.fromarray((a * 255 + 0.5).astype(np.uint8), mode).save(path, optimize=True)


def write(name, color, height, nstrength, rough, metal=None, emissive=None):
    save(color, f"{OUT}/{name}_color.png")
    save(normal_map(height, nstrength), f"{OUT}/{name}_normal.png")
    save(rough, f"{OUT}/{name}_roughness.png")
    if metal is not None:
        save(metal, f"{OUT}/{name}_metalness.png")
    if emissive is not None:
        save(emissive, f"{OUT}/{name}_emissive.png")
    print("wrote", name)


def rgb(*c):
    return np.array(c, np.float32) / 255


def lerp(a, b, t):
    t = np.asarray(t)
    if t.ndim == 2:
        t = t[..., None]
    return a + (b - a) * t


YY, XX = np.mgrid[0:N, 0:N].astype(np.float32)


def cells(count, seed, n=N):
    """Wrapping Voronoi: (distance to nearest point, distance to 2nd nearest, nearest index)."""
    r = np.random.default_rng(seed)
    pts = r.random((count, 2)) * n
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    d1 = np.full((n, n), 1e9, np.float32)
    d2 = np.full((n, n), 1e9, np.float32)
    idx = np.zeros((n, n), np.int32)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(xx - px)
        dx = np.minimum(dx, n - dx)
        dy = np.abs(yy - py)
        dy = np.minimum(dy, n - dy)
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < d1
        d2 = np.where(closer, d1, np.minimum(d2, d))
        idx = np.where(closer, i, idx)
        d1 = np.where(closer, d, d1)
    return d1, d2, idx


def crack_mask(seed, count, n=N, length=(60, 220), width=1.6):
    """Wrapping hairline cracks drawn as jittered random walks (drawn 3x3 for seamless wrap)."""
    r = np.random.default_rng(seed)
    im = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = r.random() * n, r.random() * n
        ang = r.random() * np.pi * 2
        pts = [(x, y)]
        for _ in range(int(r.uniform(*length) / 6)):
            ang += r.normal(0, 0.45)
            x += np.cos(ang) * 6
            y += np.sin(ang) * 6
            pts.append((x, y))
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                d.line([(px + ox, py + oy) for px, py in pts], fill=255, width=max(1, int(width)))
    a = np.asarray(im).astype(np.float32) / 255
    return np.clip(blur(a, 0.6) * 1.4, 0, 1)


# ---------------------------------------------------------------- 1. red-oxide floor (baked)
def red_oxide():
    tiles = 2  # 2 x 2 tiles per texture
    ts = N // tiles
    tx, ty = (XX // ts).astype(int), (YY // ts).astype(int)
    r = np.random.default_rng(11)
    tile_shift = r.normal(0, 1, (tiles, tiles, 3)) * np.array([0.05, 0.03, 0.025])  # per-tile colour variation
    base = rgb(150, 50, 36)
    col = base + tile_shift[ty, tx]
    mott = fbm(12, [90, 24, 5], [1, 0.5, 0.25])
    # Trowel swirls: arcs of polish around a few centres per tile.
    sw = np.zeros((N, N), np.float32)
    for k in range(10):
        cx, cy = r.random() * N, r.random() * N
        dx = np.minimum(np.abs(XX - cx), N - np.abs(XX - cx))
        dy = np.minimum(np.abs(YY - cy), N - np.abs(YY - cy))
        d = np.sqrt(dx * dx + dy * dy)
        sw += np.sin(d / r.uniform(5, 9) + noise(30 + k, 20) * 1.5) * np.exp(-d / 180)
    lum = 1 + 0.07 * mott + 0.02 * sw
    col = col * lum[..., None]
    # Grout lines at tile edges.
    gx = np.minimum(XX % ts, ts - XX % ts)
    gy = np.minimum(YY % ts, ts - YY % ts)
    g = 1 - sstep(2.0, 5.0, np.minimum(gx, gy))
    cr = crack_mask(13, 6, length=(40, 160), width=1)
    col = lerp(col, rgb(70, 30, 24), np.maximum(g * 0.85, cr * 0.5))
    wear = sstep(0.6, 1.8, fbm(14, [120, 30], [1, 0.4]))  # duller, slightly lighter worn patches
    col = lerp(col, col * 1.08 + 0.02, wear * 0.5)
    h = -g * 2.0 - cr * 0.6 + 0.05 * mott + 0.03 * noise(15, 1.0)
    rough = 0.22 + 0.06 * mott * 0.5 + wear * 0.18 + g * 0.55 + cr * 0.2
    write("redoxide", col, h, 5.0, rough)


# ---------------------------------------------------------------- 2. lime plaster (tinted)
def lime_plaster():
    big = fbm(21, [140, 40], [1, 0.5])
    fine = noise(22, 1.2)
    brush = noise(23, 3, aniso=(0.06, 1.0))  # horizontal brush streaks
    pits = sstep(2.6, 3.4, noise(24, 1.5))
    lum = 0.93 + 0.035 * big + 0.012 * fine + 0.02 * brush - 0.12 * pits
    col = lum[..., None] * rgb(255, 251, 244)
    h = 0.8 * fbm(25, [26, 8], [1, 0.4]) + 0.25 * fine + 0.3 * brush - 1.5 * pits
    rough = 0.82 + 0.05 * big - 0.04 * brush
    write("limeplaster", col, h, 1.2, rough)


# ---------------------------------------------------------------- 3. peeling paint (tinted)
def peeling_paint():
    brush = noise(31, 3, aniso=(0.08, 1.0))
    m = fbm(32, [34, 10, 3], [1, 0.45, 0.2])
    peel = sstep(1.25, 1.35, m)  # ~10% of the wall has lost its paint
    edge = sstep(1.05, 1.25, m) - peel  # thin band of lifting paint around each patch
    deep = sstep(2.05, 2.2, m)  # deepest patches show bare masonry
    streak = sstep(0.4, 2.0, noise(33, 2, aniso=(1.0, 0.04)))  # vertical rain streaks
    lum = 0.93 + 0.02 * brush - 0.05 * streak
    lum = lum - 0.12 * peel + 0.06 * peel * noise(34, 1.0) - 0.25 * deep
    under = 0.92 + 0.0 * peel  # the under-layer reads paler (warmer) than the paint
    col = lum[..., None] * rgb(255, 250, 240)
    col = lerp(col, (lum * under)[..., None] * rgb(255, 240, 222), peel)
    # Shadow on the lower-right of each lifted edge, light on the upper-left (lit from above).
    sh = np.roll(np.roll(edge, 2, 0), 2, 1) - edge
    col = col * (1 - np.clip(sh, 0, 1) * 0.35)[..., None]
    h = 0.3 * brush - 1.2 * peel - 0.8 * deep + 0.9 * edge + 0.15 * noise(35, 1)
    rough = 0.68 + 0.25 * peel + 0.05 * streak
    write("peelpaint", col, h, 3.0, rough)


# ---------------------------------------------------------------- 4. teak (tinted)
def teak():
    warp = fbm(41, [160, 50], [1, 0.4]) * 22 + noise(42, 6, aniso=(0.15, 1.0)) * 3
    rings = np.sin((YY + warp) * 2 * np.pi / 18)  # grain runs along X (U)
    rings = np.sign(rings) * np.abs(rings) ** 0.6
    pores = sstep(1.6, 2.6, noise(43, 0.8, aniso=(0.04, 1.0)))
    flecks = noise(44, 2, aniso=(0.1, 1.0))
    lum = 0.82 + 0.10 * rings + 0.04 * flecks - 0.18 * pores
    col = lum[..., None] * rgb(255, 238, 220)
    h = 0.6 * rings + 0.3 * flecks - 1.2 * pores
    rough = 0.6 - 0.06 * rings + 0.2 * pores
    write("teak", col, h, 1.6, rough)


# ---------------------------------------------------------------- 5. Mangalore clay roof tiles (baked)
def clay_tiles():
    cols_, rows_ = 6, 5
    tw, th = N / cols_, N / rows_
    cx = (XX // tw).astype(int)
    cy = (YY // th).astype(int)
    u = (XX % tw) / tw
    v = (YY % th) / th  # v runs down the slope (V = down the roof)
    r = np.random.default_rng(51)
    palette = np.array([rgb(196, 86, 50), rgb(178, 72, 42), rgb(206, 104, 60), rgb(164, 62, 38),
                        rgb(188, 96, 64), rgb(150, 70, 52)])
    pick = r.integers(0, len(palette), (rows_, cols_))
    shade = 1 + r.normal(0, 0.06, (rows_, cols_))  # tile colour variation
    base = palette[pick][cy, cx] * shade[cy, cx][..., None]
    # Profile: a convex tile with two shallow ridges; each tile slopes so its lower edge stands
    # proud of the next row's top (the overlap).
    prof = np.sin(np.pi * u) ** 0.5 + 0.18 * np.cos(4 * np.pi * u)
    h = prof * 1.2 + v * 1.4
    lip = sstep(0.9, 0.97, v) * (1 - sstep(0.97, 1.0, v))
    h = h + lip * 0.4
    gap = 1 - sstep(0.0, 0.035, np.minimum(u, 1 - u))  # dark seam between columns
    occl = 1 - sstep(0.0, 0.28, v)  # shadowed top of each tile, under the row above
    dust = fbm(52, [60, 12], [1, 0.4])
    moss_m = sstep(1.2, 1.9, fbm(53, [30, 6], [1, 0.5])) * (occl * 0.7 + gap * 0.6 + 0.2)
    col = base * (1 + 0.06 * dust)[..., None] * (1 - 0.45 * occl - 0.5 * gap)[..., None]
    col = lerp(col, col * 1.12 + 0.04, sstep(0.6, 1.0, prof) * 0.3)  # sun-bleached ridges
    col = lerp(col, rgb(86, 92, 48), np.clip(moss_m, 0, 0.8))
    col = col + 0.025 * noise(54, 1.0)[..., None]
    h = h - gap * 1.0 + 0.05 * noise(55, 1)
    rough = 0.78 + 0.1 * occl + 0.1 * moss_m - 0.05 * prof
    write("claytile", col, h, 5.0, rough)


# ---------------------------------------------------------------- 6. village grass (baked)
def grass():
    big = fbm(61, [200, 70], [1, 0.5])
    blades = sum(noise(62 + k, 1.1, aniso=(1.0, 0.18) if k % 2 else (0.18, 1.0)) for k in range(4)) / 2
    dry = sstep(0.3, 1.6, big)
    dirt = sstep(1.5, 2.1, fbm(63, [50, 12], [1, 0.5]))
    green = lerp(rgb(78, 142, 50), rgb(122, 176, 66), sstep(-1.5, 1.5, big + 0.3 * blades))
    col = lerp(green, rgb(164, 162, 82), dry * 0.55)
    col = col * (1 + 0.16 * blades)[..., None]
    col = lerp(col, rgb(142, 112, 76) * (1 + 0.08 * noise(64, 1.5))[..., None], dirt)
    r = np.random.default_rng(65)  # a few tiny flowers
    fl = np.zeros((N, N), np.float32)
    flc = np.zeros((N, N, 3), np.float32)
    for _ in range(140):
        x, y = r.integers(0, N, 2)
        c = [rgb(255, 230, 80), rgb(250, 250, 240), rgb(240, 120, 160)][r.integers(0, 3)]
        fl[y - 1:y + 2, x - 1:x + 2] = 1
        flc[y - 1:y + 2, x - 1:x + 2] = c
    col = lerp(col, flc, fl * (1 - dirt))
    h = 0.8 * blades - 0.6 * dirt + 0.3 * noise(66, 4)
    rough = 0.88 + 0.06 * dirt
    write("grass", col, h, 2.0, rough)


# ---------------------------------------------------------------- 7. packed mud street (tinted)
def mud():
    big = fbm(71, [120, 30, 6], [1, 0.5, 0.25])
    damp = sstep(0.8, 1.8, fbm(72, [80, 20], [1, 0.4]))
    d1, d2, idx = cells(900, 73)
    r = np.random.default_rng(74)
    size = r.uniform(2.5, 7.0, 900)[idx]
    peb = 1 - sstep(size * 0.55, size, d1)  # pebbles
    keep = (r.random(900) < 0.55)[idx]
    peb = peb * keep
    tone = r.uniform(0.95, 1.25, 900)[idx]
    lum = 0.86 + 0.06 * big - 0.12 * damp
    col = lum[..., None] * rgb(255, 246, 234)
    pc = (tone * 0.95)[..., None] * rgb(240, 236, 228)
    col = lerp(col, pc * (1 - 0.25 * (d1 / np.maximum(size, 1)))[..., None], peb)
    ring = sstep(0.0, 0.25, peb) - sstep(0.25, 0.6, peb)  # dark contact shadow round each pebble
    col = col * (1 - 0.25 * np.clip(ring, 0, 1))[..., None]
    h = 0.4 * big + 1.6 * np.sqrt(np.clip(peb, 0, 1)) - 0.3 * damp
    rough = 0.94 - 0.15 * damp - 0.15 * peb
    write("mud", col, h, 3.0, rough)


# ---------------------------------------------------------------- 8. hammered brass (baked)
def brass():
    d1, d2, idx = cells(700, 81)
    dimple = (d1 / 28.0) ** 2  # hammer marks: each cell is a shallow cup
    dimple = np.clip(dimple, 0, 1)
    edge = 1 - sstep(0.0, 3.0, d2 - d1)
    scratches = sstep(2.2, 3.2, noise(82, 0.6, aniso=(0.03, 1.0)) + noise(83, 0.6, aniso=(1.0, 0.05)) * 0.6)
    tarnish = sstep(0.3, 1.6, fbm(84, [70, 20], [1, 0.5])) * 0.7 + edge * 0.3
    col = rgb(214, 168, 78) * (1 + 0.06 * (1 - dimple))[..., None]
    col = lerp(col, rgb(96, 80, 48), tarnish * 0.55)
    col = col * (1 + 0.1 * scratches)[..., None]
    h = dimple * 1.0 + edge * 0.3 + scratches * 0.05
    rough = 0.22 + 0.1 * dimple + 0.3 * tarnish - 0.08 * scratches
    metal = 1 - 0.4 * tarnish
    write("brass", col, h, 4.0, rough, metal=metal)


# ---------------------------------------------------------------- 9. glowing embers (baked, emissive)
def embers():
    d1, d2, idx = cells(260, 91)
    crack = 1 - sstep(0.0, 4.0 + 3 * noise(92, 10), d2 - d1)
    r = np.random.default_rng(93)
    heat_cell = r.uniform(0, 1, 260)[idx]
    flick = sstep(0.0, 1.5, fbm(94, [40, 10], [1, 0.4]))
    char = rgb(34, 30, 28) * (0.8 + 0.4 * heat_cell)[..., None] * (1 + 0.15 * noise(95, 1.2))[..., None]
    glow_col = lerp(rgb(255, 70, 20), rgb(255, 190, 70), crack)
    hot = np.clip(crack + flick * 0.35 * heat_cell, 0, 1)
    col = lerp(char, glow_col, hot)
    em = np.clip(hot ** 1.3, 0, 1)
    h = -crack * 1.5 + 0.3 * noise(96, 3)
    rough = 0.95 - 0.3 * crack
    write("embers", col, h, 4.0, rough, emissive=em)


# ---------------------------------------------------------------- decals (RGBA, true colour)
def blob_alpha(seed, n, scale=0.36, rough=0.22):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n - 0.5
    d = np.sqrt(xx * xx + yy * yy)
    return (scale - d) / scale + rough * noise(seed, n / 40, n) + 0.12 * noise(seed + 1, n / 160, n)


def bricks(n, seed):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    bh, bw = n / 9, n / 4.5
    row = (yy // bh).astype(int)
    off = (row % 2) * bw / 2
    bx = ((xx + off) // bw).astype(int)
    r = np.random.default_rng(seed)
    tone = r.uniform(0.8, 1.15, (20, 20))[row % 20, bx % 20]
    mortar = 1 - sstep(1.5, 4, np.minimum(np.minimum(yy % bh, bh - yy % bh), np.minimum((xx + off) % bw, bw - (xx + off) % bw)))
    c = rgb(160, 70, 48) * tone[..., None] * (1 + 0.1 * noise(seed, 1.5, n))[..., None]
    return lerp(c, rgb(196, 186, 168), mortar)


def peel_decal(seed, path):
    n = 512
    m = blob_alpha(seed, n)
    inside = sstep(0.0, 0.04, m)
    lime = rgb(244, 238, 222) * (0.96 + 0.04 * noise(seed + 2, 2, n))[..., None]
    brick_m = sstep(0.55, 0.6, m + 0.25 * noise(seed + 3, 14, n))
    col = lerp(lime, bricks(n, seed), brick_m)
    rim = sstep(-0.04, 0.0, m) - inside  # ragged paint lip
    shadow = np.clip(np.roll(np.roll(inside, -3, 0), -3, 1) - inside, 0, 1)  # lip shadow, lower right
    col = col * (1 - 0.4 * np.roll(np.roll(rim, 2, 0), 2, 1))[..., None]
    col = lerp(col, rgb(70, 50, 40), shadow * 0.6)
    a = np.clip(inside + rim * 0.9 + shadow * 0.5, 0, 1)
    save(np.dstack([col, a]), path)


def decals():
    for i in range(3):
        peel_decal(101 + i * 10, f"{DEC}/peel_{i + 1}.png")
    # Grime band for wall bottoms: dark, fading up, ragged.
    w, hgt = 1024, 256
    yy = np.mgrid[0:hgt, 0:w][0].astype(np.float32) / hgt
    nz = noise(120, 8, 1024)[:hgt, :] * 0.18 + noise(121, 30, 1024)[:hgt, :] * 0.2
    a = np.clip((yy - 0.25 + nz) * 1.3, 0, 1) ** 1.5 * 0.75
    col = np.dstack([np.full((hgt, w), v) for v in rgb(70, 54, 40)])
    save(np.dstack([col, a]), f"{DEC}/grime.png")
    # Hairline cracks (non-wrapping decal).
    cr = crack_mask(130, 5, n=512, length=(120, 300), width=2)
    save(np.dstack([np.full((512, 512, 3), 0.18), cr * 0.8]), f"{DEC}/cracks.png")
    # Rain streaks from a sill or cornice down.
    yy = np.mgrid[0:512, 0:512][0].astype(np.float32) / 512
    st = sstep(0.2, 1.6, noise(140, 1.5, 512, aniso=(1.0, 0.03)))
    a = st * np.clip(1.1 - yy * 1.2, 0, 1) * 0.55
    save(np.dstack([np.full((512, 512, 3), 0.0) + rgb(64, 58, 50), a]), f"{DEC}/rainstreak.png")
    # Ground splats (texture splatting on the grass): bare-earth and dry-grass patches.
    for i, (c1, c2) in enumerate([(rgb(150, 116, 78), rgb(120, 92, 62)), (rgb(172, 166, 88), rgb(140, 140, 70))]):
        n = 512
        m = blob_alpha(150 + i, n, 0.4, 0.3)
        a = sstep(-0.05, 0.35, m)
        col = lerp(c1, c2, sstep(-1, 1, noise(152 + i, 3, n)))
        save(np.dstack([col, a * 0.92]), f"{DEC}/splat_{i + 1}.png")
    # Caustics: two ridged-noise layers give the bright net of light under water.
    n = 512
    c = np.zeros((n, n), np.float32)
    for k in range(2):
        nz = noise(160 + k, 18, n)
        c += (1 - np.clip(np.abs(nz) * 2.2, 0, 1)) ** 6
    c = np.clip(c / c.max() * 1.4, 0, 1)
    save(np.dstack([np.ones((n, n, 3)) * rgb(220, 250, 255), c]), f"{DEC}/caustics.png")
    rooms()


def rooms():
    """Painted one-point-perspective rooms seen through a window (fake interior mapping)."""
    specs = [
        ("room_1", (238, 206, 120), (190, 70, 50), (150, 52, 36)),
        ("room_2", (150, 196, 214), (120, 74, 40), (150, 52, 36)),
        ("room_3", (230, 170, 170), (70, 120, 90), (120, 90, 60)),
    ]
    for k, (name, wall, accent, floor) in enumerate(specs):
        W, H = 512, 640
        im = Image.new("RGB", (W, H))
        d = ImageDraw.Draw(im)
        bx0, by0, bx1, by1 = 150, 160, 362, 440  # back wall
        dark = lambda c, f: tuple(int(v * f) for v in c)
        d.polygon([(0, 0), (W, 0), (bx1, by0), (bx0, by0)], fill=dark(wall, 0.78))  # ceiling
        d.polygon([(0, H), (W, H), (bx1, by1), (bx0, by1)], fill=floor)  # floor
        d.polygon([(0, 0), (bx0, by0), (bx0, by1), (0, H)], fill=dark(wall, 0.62))  # left wall
        d.polygon([(W, 0), (bx1, by0), (bx1, by1), (W, H)], fill=dark(wall, 0.7))  # right wall
        d.rectangle([bx0, by0, bx1, by1], fill=wall)
        d.rectangle([bx0, by1 - 40, bx1, by1], fill=dark(accent, 0.9))  # dado band
        d.rectangle([bx0 + 30, by0 + 50, bx0 + 100, by0 + 140], fill=(80, 50, 30))  # framed picture
        d.rectangle([bx0 + 36, by0 + 56, bx0 + 94, by0 + 134], fill=accent)
        d.rectangle([bx1 - 90, by0 + 120, bx1 - 20, by0 + 128], fill=(90, 56, 30))  # shelf
        for i in range(3):
            x = bx1 - 82 + i * 22
            d.ellipse([x, by0 + 96, x + 16, by0 + 120], fill=(205, 160, 70))  # brass pots
        # Floor lines in perspective.
        for i in range(1, 6):
            t = i / 6
            d.line([(bx0 + (bx1 - bx0) * t, by1), (W * t, H)], fill=dark(floor, 0.8), width=2)
        # Hanging lamp and its warm pool of light.
        lx = (bx0 + bx1) // 2 + (k - 1) * 40
        d.line([(lx, 0), (lx, by0 + 40)], fill=(40, 30, 20), width=3)
        d.ellipse([lx - 14, by0 + 34, lx + 14, by0 + 62], fill=(255, 228, 150))
        glow = Image.new("L", (W, H), 0)
        ImageDraw.Draw(glow).ellipse([lx - 170, by0 - 80, lx + 170, by0 + 260], fill=110)
        glow = glow.filter(ImageFilter.GaussianBlur(70))
        warm = Image.new("RGB", (W, H), (255, 214, 140))
        im = Image.composite(warm, im, glow)
        # Vignette: the room darkens toward the window edges, which sells the depth.
        v = Image.new("L", (W, H), 0)
        ImageDraw.Draw(v).rectangle([60, 60, W - 60, H - 60], fill=255)
        v = v.filter(ImageFilter.GaussianBlur(60))
        im = Image.composite(im, Image.new("RGB", (W, H), (20, 14, 10)), v)
        im.save(f"{DEC}/{name}.png", optimize=True)


if __name__ == "__main__":
    for f in (red_oxide, lime_plaster, peeling_paint, teak, clay_tiles, grass, mud, brass, embers):
        f()
    decals()
    print("wrote decals")
