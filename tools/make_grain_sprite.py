"""Draw the rice-grain particle sprite: a 2x2 flipbook of jaggery-coated rice grains on transparency.

Used by the eating particles (FxController "PongalGrains", FlipbookLayout Grid2x2, mode Random).
Each cell is one variant: a single grain, a slightly bent swollen grain, two grains stuck together,
and a grain with a blob of jaggery syrup. Grains are shaded ellipsoids lit from the top left, with
soft lumps so they look cooked, and an amber jaggery coat that pools toward the edges.

Usage: python3 tools/make_grain_sprite.py <out.png>   (needs Pillow and NumPy)
"""
import sys

import numpy as np
from PIL import Image

CELL = 128
SS = 4  # supersampling for smooth edges
LIGHT = np.array([-0.45, -0.55, 0.7])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
HALF = LIGHT + np.array([0, 0, 1.0])
HALF = HALF / np.linalg.norm(HALF)
GRAIN_DARK = np.array([150, 92, 30], float)  # jaggery in the creases
GRAIN_LIGHT = np.array([246, 216, 156], float)  # cooked rice under a thin jaggery coat
SYRUP_DARK = np.array([96, 46, 12], float)
SYRUP_LIGHT = np.array([214, 134, 46], float)

rng = np.random.default_rng(7)


def bumps(shape, scale):
    """Soft random lumps, -0.5..0.5."""
    n = rng.normal(size=(shape[0] // scale + 2, shape[1] // scale + 2))
    n = (n - n.min()) / (n.max() - n.min())
    img = Image.fromarray((n * 255).astype(np.uint8)).resize((shape[1], shape[0]), Image.BICUBIC)
    return np.asarray(img).astype(float) / 255 - 0.5


def grain(px, py, c, angle_deg, a, b, bend=0.0):
    """A rice grain as an ellipsoid: centre c, half length a, half width b (pixels), optional bend.
    Returns (edge distance in pixels, negative inside; height 0-1)."""
    ang = np.radians(angle_deg)
    ca, sa = np.cos(ang), np.sin(ang)
    u = (px - c[0]) * ca + (py - c[1]) * sa
    v = -(px - c[0]) * sa + (py - c[1]) * ca
    v = v - bend * b * (u / a) ** 2
    q = (u / a) ** 2 + (v / b) ** 2
    d = (np.sqrt(q) - 1) * b
    h = np.sqrt(np.clip(1 - q, 0, 1))
    return d, h


def shade(d, h, dark, light, gloss):
    h = h * (1 + 0.18 * bumps(h.shape, 10 * SS))
    gy, gx = np.gradient(h * 22 * SS)
    n = np.stack([-gx, -gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9
    lam = np.clip(n @ LIGHT, 0, 1)
    spec = np.clip(n @ HALF, 0, 1) ** 18 * gloss * 0.5
    col = dark + (light - dark) * (0.22 + 0.78 * lam)[..., None] + 255 * spec[..., None]
    # Thin jaggery coat: amber toward the edges, where it pools around the grain.
    coat = np.clip(1 - h * 1.8, 0, 1)[..., None]
    col = col * (1 - 0.5 * coat) + np.array([168, 94, 24]) * 0.5 * coat
    alpha = np.clip(-d + 0.5, 0, 1)
    return col, alpha


def draw(layers):
    """layers: list of ((d, h), dark, light, gloss); later layers sit on top."""
    size = CELL * SS
    col = np.zeros((size, size, 3))
    alpha = np.zeros((size, size))
    for (d, h), dark, light, gloss in layers:
        c, a = shade(d, h, dark, light, gloss)
        col = c * a[..., None] + col * (1 - a[..., None])
        alpha = a + alpha * (1 - a)
    img = np.dstack([np.clip(col, 0, 255), alpha * 255]).astype(np.uint8)
    return Image.fromarray(img).resize((CELL, CELL), Image.LANCZOS)


def main(out):
    size = CELL * SS
    py, px = np.mgrid[0:size, 0:size].astype(float) + 0.5
    s = SS
    G = (GRAIN_DARK, GRAIN_LIGHT, 0.8)
    cells = [
        # A single grain.
        draw([(grain(px, py, np.array([64, 64]) * s, -35, 46 * s, 18 * s), *G)]),
        # A slightly bent, swollen grain.
        draw([(grain(px, py, np.array([64, 70]) * s, 8, 46 * s, 20 * s, bend=0.45), *G)]),
        # Two grains stuck together.
        draw([
            (grain(px, py, np.array([56, 46]) * s, -12, 38 * s, 16 * s), *G),
            (grain(px, py, np.array([72, 82]) * s, -24, 40 * s, 16 * s), *G),
        ]),
        # A grain with a glossy blob of jaggery syrup.
        draw([
            (grain(px, py, np.array([64, 64]) * s, -20, 46 * s, 18 * s), *G),
            (grain(px, py, np.array([56, 62]) * s, -30, 15 * s, 10 * s), SYRUP_DARK, SYRUP_LIGHT, 1.6),
        ]),
    ]
    sheet = Image.new("RGBA", (CELL * 2, CELL * 2), (0, 0, 0, 0))
    for i, c in enumerate(cells):
        sheet.paste(c, ((i % 2) * CELL, (i // 2) * CELL))
    # Bleed colour into transparent texels so texture filtering doesn't draw dark fringes.
    arr = np.asarray(sheet).astype(float)
    rgb, a = arr[..., :3], arr[..., 3:] / 255
    acc, w = rgb * a, a.copy()
    for _ in range(6):
        acc2, w2 = acc.copy(), w.copy()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            acc2 += np.roll(acc, (dy, dx), (0, 1))
            w2 += np.roll(w, (dy, dx), (0, 1))
        acc, w = acc2, w2
    out_rgb = np.where(a > 0, rgb, acc / np.maximum(w, 1e-6))
    Image.fromarray(np.dstack([out_rgb, arr[..., 3]]).astype(np.uint8)).save(out)
    print("written", out)


if __name__ == "__main__":
    main(sys.argv[1])
