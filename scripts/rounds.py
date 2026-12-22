#!/usr/bin/env python3
"""Turns the thesis generator's own pictures (about/thesis/gan-*.jpg) into four small height maps: python3 scripts/rounds.py"""
import base64, pathlib
from PIL import Image
root = pathlib.Path(__file__).resolve().parent.parent; W, H = 84, 40
def signed(im, x0):  # colour back to a signed value: red is above zero, blue below, white is zero
    p = im.crop((x0, 36, x0 + 651, 360)).convert("RGB"); w, h = p.size; d = [p.getpixel((x, y)) for y in range(h) for x in range(w)]; rows = []
    for y in range(h):
        r = [(1 if a >= c else -1) * (max(a, b, c) - min(a, b, c)) / max(a, b, c, 1) for a, b, c in d[y * w:(y + 1) * w]]; m = sorted(r)[w // 2]; rows.append([v - m for v in r])
    return rows
out = []
for n in ("0000", "0100", "0500", "1000"):
    im = Image.open(root / f"about/thesis/gan-{n}.jpg"); a, b = signed(im, 43), signed(im, 735); h, w = len(a), len(a[0]); cells = []
    for j in range(H):
        for i in range(W):
            ys = range(j * h // H, (j + 1) * h // H); xs = range(i * w // W, (i + 1) * w // W); cells.append(sum((a[y][x] ** 2 + b[y][x] ** 2) ** 0.5 for y in ys for x in xs) / (len(ys) * len(xs)))
    s = sorted(cells); lo, hi = s[len(s) // 10], s[int(len(s) * 0.995)]; out.append(base64.b64encode(bytes(int(max(0, min(1, (c - lo) / (hi - lo))) * 255) for c in cells)).decode())
(root / "web/world/rounds.js").write_text("// Made by scripts/rounds.py from about/thesis/gan-*.jpg: the generator's output after 0, 100, 500 and 1,000 rounds, 84 by 40.\nwindow.ROUNDS = " + str(out).replace("'", '"') + ";\n", encoding="utf8"); print("rounds", [len(o) for o in out])
