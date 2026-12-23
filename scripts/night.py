#!/usr/bin/env python3
"""The night outside the windows: python3 -I scripts/night.py <folder with the downloads>
By day the rooms look out over water. This makes the same place after dark: far-off lights, out of focus, over that same water.
The lights come from another free photograph (Poly Haven, CC0). They are lowered, mirrored and blurred, so no true city can be recognised."""
import base64, io, json, pathlib, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.signal import fftconvolve
RAW = pathlib.Path(sys.argv[1]); OUT = pathlib.Path(__file__).resolve().parent.parent / "web/world/pack/sky-city.js"; W, H = 4096, 2048; Image.MAX_IMAGE_PIXELS = None
def load(folder): x = (np.asarray(Image.open(RAW / folder / "sky.jpg").convert("RGB").resize((W, H), Image.LANCZOS), np.float32) / 255) ** 2.2; return x / (1.04 - x)  # Bright spots get their strength back.
city, sea, mid = load("shanghai_bund"), load("venice_sunset"), H // 2

# The far shore: half of the horizon and its mirror image, so the picture closes on itself. Tall towers are pressed down.
a = int(0.315 * W); half = city[:, a:a + W // 2].copy(); plain = np.concatenate([half, half[:, ::-1]], 1)
for x0, x1, to in ((1050, 1180, -150), (1372, 1470, -112), (1180, 1300, -420)):  # The famous towers give way to a plain stretch of shore.
    n = x1 - x0; k = np.clip(np.minimum(np.arange(n), np.arange(n)[::-1]) / 18, 0, 1)[None, :, None].astype(np.float32); half[:, x0:x1] = half[:, x0:x1] * (1 - k) + half[:, x0 + to:x1 + to] * k
ring = np.concatenate([half, half[:, ::-1]], 1)
u = np.arange(mid, 0, -1, dtype=np.float32); src = np.clip(0.496 * H - u * (1 + 1.3 * np.exp(-(u / 170) ** 2)), 0, None); lo = src.astype(int); f = (src - lo)[:, None, None]; top = ring[lo] * (1 - f) + ring[lo + 1] * f; back = plain[lo] * (1 - f) + plain[lo + 1] * f
grey = top.mean(2, keepdims=True); top = grey + (top - grey) * 0.62; top *= 1 + (np.array([1.16, 0.98, 0.68], np.float32) - 1) * np.clip(grey * 4, 0, 1)
r = 10; y, x = np.mgrid[-r:r + 1, -r:r + 1]; disc = np.clip(r + 0.5 - np.hypot(x, y), 0, 1).astype(np.float32); disc /= disc.sum(); wide = np.pad(top, ((r, r), (r, r), (0, 0)), "wrap"); wide[:r] = wide[r]; wide[-r:] = wide[-r - 1]
soft = np.dstack([fftconvolve(wide[..., c], disc, "valid") for c in range(3)]).clip(0); near = np.exp(-(u / 420) ** 4)[:, None, None]; top = soft * near + top * (1 - near)
sky = np.array([0.0075, 0.0105, 0.024], np.float32) * (0.55 + 1.5 * np.exp(-u / 210))[:, None, None]; haze = gaussian_filter(np.minimum(back, 0.16), (14, 170, 0), mode=("nearest", "wrap", "nearest")); high = np.clip((u - 330) / 260, 0, 1)[:, None, None]; back = (haze * (1 - high) + back * high) * np.array([0.30, 0.38, 0.60], np.float32) * (1 - 0.4 * high)
k = np.clip((top.mean(2, keepdims=True) - 0.19) / 0.3, 0, 1) * (1 - np.clip((u - 66) / 60, 0, 1) ** 0.6)[:, None, None]; top = back + top * k * np.array([0.9, 0.86, 0.82], np.float32) + sky; top[-7:] *= np.linspace(0.8, 0.2, 7, dtype=np.float32)[:, None, None]

# The water: the ripples of the daytime photograph, holding long reflections of the lights.
patch = sea[int(0.507 * H):int(0.60 * H), int(0.37 * W):int(0.51 * W)].mean(2); patch = patch / gaussian_filter(patch, (26, 60)); n = W // 4; rows = (patch.shape[0] - 1) * (1 - np.exp(-np.arange(mid) / (patch.shape[0] - 1)))
tile = map_coordinates(patch, np.meshgrid(rows.astype(np.float32), np.linspace(0, patch.shape[1] - 1, n), indexing="ij"), order=1); w = np.concatenate([tile, tile[:, ::-1]] * 2, 1).clip(0.2, 2.6)[..., None]
d = np.arange(mid, dtype=np.float32); glow = gaussian_filter(top[::-1], (30, 5, 0), mode=("nearest", "wrap", "nearest")); smear = np.empty_like(glow); run = glow[0].copy()
for i in range(mid): run = run * 0.986 + glow[i] * 0.014; smear[i] = run  # Each light stretches towards the viewer.
bottom = (smear * 0.95 + glow * 0.12) * (0.16 + 0.9 * w ** 2.4) * (0.22 + 0.78 * np.exp(-d / 330))[:, None, None] + np.array([0.0016, 0.0032, 0.0085], np.float32) * w
out = np.concatenate([top, bottom]); m = out.mean(2, keepdims=True); out = (m + (out - m) * 1.12).clip(0); m = out.max(2, keepdims=True); out = out / (1 + m / 1.9); m = out.max(2, keepdims=True); out = (1.04 * out / (1 + m)).clip(0, 1) ** (1 / 2.2); im = Image.fromarray((out * 255 + np.random.default_rng(1).random(out.shape)).clip(0, 255).astype("uint8"))
b = io.BytesIO(); im.save(b, "WEBP", quality=76, method=6); OUT.write_text(f'(window.PACK ||= {{}})["sky-city"] = {json.dumps("data:image/webp;base64," + base64.b64encode(b.getvalue()).decode())};\n', encoding="utf8"); print(OUT.name, OUT.stat().st_size // 1024, "KB")
if len(sys.argv) > 2: im.save(sys.argv[2])
