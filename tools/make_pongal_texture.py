"""Generate seamless pongal surface textures (colour, normal, roughness) for a Roblox MaterialVariant.

The colour map is kept light and nearly neutral (cream rice grains with soft dal patches and a
few tiny specks) because each lump's Part.Color tints it in game: ven lumps tint it yellow,
sakkarai lumps tint it jaggery brown.

Usage: python3 tools/make_pongal_texture.py <out_dir>   (needs Pillow and NumPy)
"""
import math
import sys

import numpy as np
from PIL import Image

N = 512  # texture size; the material tiles every StudsPerTile studs
rng = np.random.default_rng(20270114)  # Thai Pongal 2027


def tileable_noise(octaves=((8, 1.0), (16, 0.5), (32, 0.25))):
    """Smooth, seamless value noise built from wrapped bilinear-upsampled random grids."""
    out = np.zeros((N, N), np.float32)
    for cells, amp in octaves:
        g = rng.random((cells, cells)).astype(np.float32)
        ys = np.arange(N) * cells / N
        y0 = np.floor(ys).astype(int)
        fy = ys - y0
        fy = fy * fy * (3 - 2 * fy)
        x0, fx = y0, fy
        a = g[np.ix_(y0 % cells, x0 % cells)]
        b = g[np.ix_(y0 % cells, (x0 + 1) % cells)]
        c = g[np.ix_((y0 + 1) % cells, x0 % cells)]
        d = g[np.ix_((y0 + 1) % cells, (x0 + 1) % cells)]
        top = a + (b - a) * fx[None, :]
        bot = c + (d - c) * fx[None, :]
        out += amp * (top + (bot - top) * fy[:, None])
    out -= out.min()
    out /= out.max()
    return out


height = tileable_noise() * 0.25  # the soft mash under the grains
mash = tileable_noise(((6, 1.0), (12, 0.6)))
color = np.zeros((N, N, 3), np.float32)
# Base mash: cream with soft moong-dal yellow patches.
cream = np.array([238, 228, 200], np.float32)
dal = np.array([240, 214, 150], np.float32)
dal_w = np.clip((mash - 0.55) * 3.0, 0, 1)[..., None]
color[:] = cream * (1 - dal_w) + dal * dal_w
rough = np.full((N, N), 0.3, np.float32)  # starch glued with ghee: soft sheen everywhere


def stamp(cx, cy, length, width, angle, h_peak, col, r_val):
    """Draw one elongated grain (an ellipse dome) with wrap-around, max-blending height."""
    global height
    half = int(length / 2 + 3)
    xs = np.arange(-half, half + 1)
    X, Y = np.meshgrid(xs, xs)
    ca, sa = math.cos(angle), math.sin(angle)
    u = (X * ca + Y * sa) / (length / 2)
    v = (-X * sa + Y * ca) / (width / 2)
    r2 = u * u + v * v
    inside = r2 < 1
    dome = np.where(inside, np.sqrt(np.clip(1 - r2, 0, 1)), 0) * h_peak
    iy = (int(cy) + Y) % N
    ix = (int(cx) + X) % N
    cur = height[iy, ix]
    win = inside & (dome + 0.18 > cur)
    height[iy[win], ix[win]] = np.maximum(cur[win], dome[win] + 0.18)
    # Shade each grain: brighter centre, slightly darker rim, so grains read individually.
    shade = (0.86 + 0.14 * np.sqrt(np.clip(1 - r2, 0, 1)))[..., None]
    color[iy[win], ix[win]] = (col[None, :] * shade[win])
    rough[iy[win], ix[win]] = r_val


# Rice grains: cooked and slightly swollen, cream to pale yellow, in random directions.
for _ in range(2600):
    t = rng.random()
    col = np.array([248, 240, 214], np.float32) * (1 - t * 0.4) + np.array([242, 222, 160], np.float32) * (t * 0.4)
    stamp(rng.random() * N, rng.random() * N, 20 + rng.random() * 10, 9 + rng.random() * 3,
          rng.random() * math.pi, 0.55 + rng.random() * 0.35, col, 0.26)
# Split moong dal: small yellow flat bits.
for _ in range(420):
    col = np.array([238, 206, 120], np.float32) * (0.94 + rng.random() * 0.06)
    stamp(rng.random() * N, rng.random() * N, 9 + rng.random() * 4, 7 + rng.random() * 3,
          rng.random() * math.pi, 0.4, col, 0.3)
# A few tiny cumin seeds and pepper specks (the big ones are separate parts in game).
for _ in range(26):
    stamp(rng.random() * N, rng.random() * N, 13, 4, rng.random() * math.pi, 0.5,
          np.array([120, 92, 58], np.float32), 0.6)
for _ in range(10):
    stamp(rng.random() * N, rng.random() * N, 6, 6, 0, 0.55, np.array([48, 40, 34], np.float32), 0.55)

# Ghee: glossy patches (roughness only, plus a faint golden tint).
ghee = np.clip((tileable_noise(((5, 1.0), (10, 0.5))) - 0.62) * 4, 0, 1)
rough = np.minimum(rough, 0.3 - ghee * 0.14)  # ghee streaks 0.16-0.3
color = color * (1 - ghee[..., None] * 0.08) + np.array([250, 214, 120], np.float32) * ghee[..., None] * 0.08

# Ambient occlusion: darken the gaps between grains so each grain reads on its own.
hn = (height - height.min()) / (height.max() - height.min())
lift = np.clip(hn * 1.6, 0, 1)[..., None]
# Gaps are soft dal-and-ghee mash (warm yellow), slightly shaded; grain tops keep their colour.
mash_col = np.array([240, 216, 156], np.float32)
color = color * lift + mash_col * (1 - lift)
color = color * (0.93 + 0.07 * lift)

# Normal map from the height field (wrapped central differences), OpenGL-style (+Y up).
strength = 2.6  # soft, starchy grain pillows, no sharp pits
dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
nz = np.ones_like(height)
norm = np.sqrt(dx * dx + dy * dy + nz * nz)
nmap = np.stack([-dx / norm, dy / norm, nz / norm], -1)
nmap = ((nmap * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)

out = sys.argv[1] if len(sys.argv) > 1 else "."
# Keep the albedo bright (near white) so Part.Color sets the hue and crevices do not go muddy.
color = 255 - (255 - color) * 0.55
Image.fromarray(color.clip(0, 255).astype(np.uint8)).save(f"{out}/pongal_color.png")
Image.fromarray(nmap).save(f"{out}/pongal_normal.png")
Image.fromarray((rough * 255).clip(0, 255).astype(np.uint8)).save(f"{out}/pongal_roughness.png")
# A 2x2 preview to check the tiling seams by eye.
c = Image.open(f"{out}/pongal_color.png")
prev = Image.new("RGB", (N * 2, N * 2))
for i in range(2):
    for j in range(2):
        prev.paste(c, (i * N, j * N))
prev.save(f"{out}/pongal_tiling_preview.png")
print("written to", out)
