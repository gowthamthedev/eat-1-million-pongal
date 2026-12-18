"""Remove dark specks (peppercorns, cumin) from a seamless photo tile and warm it toward the
ven pongal reference, so the in-game garnish parts are the only spices and lumps don't show a
repeating "eye" pattern.

Usage: python3 tools/clean_photo_tile.py <in.png> <out.png>   (needs Pillow and NumPy)
"""
import sys

import numpy as np
from PIL import Image, ImageFilter

src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
a = np.asarray(im).astype(np.float32)
lum = a @ np.array([0.3, 0.59, 0.11], np.float32)
# Specks are far darker than the mash around them.
local = np.asarray(Image.fromarray(lum.astype(np.uint8)).filter(ImageFilter.MedianFilter(31))).astype(np.float32)
mask = (lum < local - 30) | (lum < 135)
mask_im = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(17)).filter(ImageFilter.GaussianBlur(2))
m = np.asarray(mask_im).astype(np.float32)[..., None] / 255
# Fill with a heavily blurred version of the tile, with specks excluded so they do not bleed
# brown into the fill. The blur is an FFT Gaussian, which wraps, so the tile stays seamless.
H, W = lum.shape
fy = np.fft.fftfreq(H)[:, None]
fx = np.fft.fftfreq(W)[None, :]
def blur(x, r):
    g = np.exp(-2 * (np.pi * r) ** 2 * (fx * fx + fy * fy))
    return np.stack([np.real(np.fft.ifft2(np.fft.fft2(x[..., i]) * g)) for i in range(x.shape[-1])], -1)
fill = blur(a * (1 - m), 14) / np.maximum(blur(1 - m, 14), 1e-3)
# Keep grain texture inside the patch: borrow the high-frequency detail from a shifted spot
# so fills are not flat blobs.
detail = a - blur(a, 6)
fill = fill + np.roll(detail * (1 - m), (23, 37), (0, 1)) * 0.8
clean = a * (1 - m) + fill * m
# Warm toward the reference: ghee-golden cream rather than pale beige...
warm = np.array([1.03, 0.98, 0.84], np.float32)
clean = clean * warm
# ...then halve the saturation and lift it a little: in game the warm sun, the colour grade and
# each lump's tint add the colour back, and at full strength the pile went orange.
grey = (clean[..., 0] * 0.3 + clean[..., 1] * 0.59 + clean[..., 2] * 0.11)[..., None]
clean = (grey + (clean - grey) * 0.5) * 1.06
Image.fromarray(np.clip(clean, 0, 255).astype(np.uint8)).save(out)
print("masked %.2f%% of pixels" % (mask.mean() * 100))
