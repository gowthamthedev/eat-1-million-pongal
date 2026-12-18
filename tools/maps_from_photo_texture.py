"""Make colour, normal and roughness maps for the pongal MaterialVariant from a seamless colour tile.

Usage: python3 tools/maps_from_photo_texture.py <colour.png> <out_dir>   (needs Pillow and NumPy)

- Height is taken from brightness (bright rice grains stand up, darker jaggery syrup sits low),
  mixed at two scales: fine for each grain's outline, broader so each grain is a rounded dome.
- Normal strength is set so the grains really tilt (Dec 8 polish: the old map only tilted ~5 degrees,
  which made the pile read smooth and plastic).
- Roughness has contrast: wet ghee/syrup between the grains is glossy, grain tops are satin.
- The white glints painted into the photo are softened, so the real lighting supplies the shine.
Everything wraps, so the tile stays seamless.
"""
import sys

import numpy as np
from PIL import Image

NORMAL_STRENGTH = 30.0  # bigger = grains stand up more
GLINT_SOFTEN = 0.55  # share of each painted glint pulled back toward its surroundings
ROUGH_GHEE, ROUGH_GRAIN = 0.16, 0.58  # glossy syrup pockets, satin grain tops


def blur(a, r):
    """Approximate Gaussian blur with wrap-around edges (3 box passes)."""
    r = max(1, int(r))
    for _ in range(3):
        for axis in (0, 1):
            acc = np.zeros_like(a)
            for k in range(-r, r + 1):
                acc += np.roll(a, k, axis)
            a = acc / (2 * r + 1)
    return a


src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB").resize((1024, 1024), Image.LANCZOS)
a = np.asarray(im).astype(np.float32) / 255

# Soften painted glints: bright, low-saturation pixels move toward the local average colour.
mx, mn = a.max(-1), a.min(-1)
sat = (mx - mn) / (mx + 1e-4)
glint = np.clip((mx - 0.78) / 0.15, 0, 1) * np.clip((0.55 - sat) / 0.3, 0, 1)
glint = blur(glint, 1)
local = np.stack([blur(a[..., c], 6) for c in range(3)], -1)
a = a + (local - a) * (glint * GLINT_SOFTEN)[..., None]
Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(f"{out}/pongal_color.png")

lum = a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11
fine = blur(lum, 1)
broad = blur(lum, 4)
h = 0.55 * fine + 0.45 * broad
h = (h - h.mean()) / (h.std() + 1e-6)
dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
n = np.stack([-dx * NORMAL_STRENGTH / 10, dy * NORMAL_STRENGTH / 10, np.ones_like(h)], -1)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
tilt = np.degrees(np.arccos(n[..., 2]))
print(f"normal tilt: mean {tilt.mean():.1f} deg, p90 {np.percentile(tilt, 90):.1f} deg")
Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"{out}/pongal_normal.png")

# Roughness: low (glossy) in the dark syrup between grains, higher on grain tops.
crown = np.clip((h + 0.4) / 1.6, 0, 1)
rough = ROUGH_GHEE + (ROUGH_GRAIN - ROUGH_GHEE) * crown
print(f"roughness: mean {rough.mean():.2f}, p10 {np.percentile(rough, 10):.2f}, p90 {np.percentile(rough, 90):.2f}")
Image.fromarray((rough * 255).astype(np.uint8)).save(f"{out}/pongal_roughness.png")
print("written to", out)
