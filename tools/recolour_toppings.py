"""Recolour the topping textures (Dec 8 polish) without touching their meshes.

The photo textures came out too orange (cashew), golden instead of dark (raisin) and neon green
(cardamom). Each texture is re-tinted from its own brightness through a colour ramp, keeping all
the photo's shading and texture detail, with a little of the original colour mixed back in.

Usage: python3 tools/recolour_toppings.py <in_dir> <out_dir>   (needs Pillow and NumPy)
Reads <in_dir>/<name>_tex.png and writes <out_dir>/<name>_tex.png. Upload the outputs as images
and put their ids in MESHES (texture) in src/client/PongalGarnish.luau.
"""
import sys

import numpy as np
from PIL import Image

# name: (ramp stops as (brightness 0-1, RGB), share of the original colour kept, contrast)
RAMPS = {
    # Ghee-roasted cashew: cream body, golden-brown toasted tips and edges.
    "Cashew": ([(0.0, (96, 52, 18)), (0.35, (176, 112, 44)), (0.6, (226, 176, 98)), (0.85, (242, 210, 148)), (1.0, (252, 236, 196))], 0.25, 1.1),
    # Dark raisin: mahogany with glossy highlights.
    "Raisin": ([(0.0, (22, 8, 6)), (0.4, (58, 24, 18)), (0.7, (104, 46, 30)), (0.9, (176, 112, 84)), (1.0, (232, 196, 170))], 0.08, 1.35),
    # Green cardamom pod, muted olive as it looks after cooking in ghee.
    "Cardamom": ([(0.0, (52, 54, 28)), (0.4, (96, 98, 54)), (0.7, (134, 134, 82)), (1.0, (184, 178, 128))], 0.12, 1.0),
}


def ramp(lum, stops):
    xs = np.array([s[0] for s in stops])
    out = np.zeros(lum.shape + (3,), np.float32)
    for c in range(3):
        out[..., c] = np.interp(lum, xs, [s[1][c] for s in stops])
    return out


def main(src, dst):
    for name, (stops, keep, contrast) in RAMPS.items():
        a = np.asarray(Image.open(f"{src}/{name}_tex.png").convert("RGB")).astype(np.float32)
        lum = (a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11) / 255
        lo, hi = np.percentile(lum, 2), np.percentile(lum, 99.5)
        t = np.clip((lum - lo) / (hi - lo), 0, 1)
        t = np.clip((t - 0.5) * contrast + 0.5, 0, 1)
        out = ramp(t, stops) * (1 - keep) + a * keep
        Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).save(f"{dst}/{name}_tex.png")
        print(name, "mean RGB", out.reshape(-1, 3).mean(0).round().tolist())


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
