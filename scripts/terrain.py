#!/usr/bin/env python3
"""Turns the thesis' two real scalograms into the height maps the page unfolds in 3D: web/terrain.js.

    scripts/terrain.py        run it again only if about/thesis/scalogram-*.jpg change

Each picture becomes 220 x 64 brightness values, one byte each. sips (on every Mac) does the scaling.
"""
import base64, pathlib, struct, subprocess, tempfile

ROOT, WIDE, HIGH = pathlib.Path(__file__).resolve().parent.parent, 220, 64
maps = {}
with tempfile.TemporaryDirectory() as folder:
    for name, file in (("normal", "scalogram-normal"), ("af", "scalogram-afib")):
        out = pathlib.Path(folder) / f"{name}.bmp"
        subprocess.run(["sips", "-s", "format", "bmp", "-z", str(HIGH), str(WIDE), str(ROOT / f"about/thesis/{file}.jpg"), "--out", str(out)], check=True, capture_output=True)
        raw = out.read_bytes()
        start, (wide, high), bits = struct.unpack_from("<I", raw, 10)[0], struct.unpack_from("<ii", raw, 18), struct.unpack_from("<H", raw, 28)[0]
        step, stride = bits // 8, (wide * bits // 8 + 3) // 4 * 4
        rows = []
        for y in range(abs(high)):  # From the bottom of the picture, its highest frequencies, to the top.
            at = start + (y if high > 0 else abs(high) - 1 - y) * stride
            rows.append([round(0.114 * raw[at + x * step] + 0.587 * raw[at + x * step + 1] + 0.299 * raw[at + x * step + 2]) for x in range(wide)])
        low, top = min(map(min, rows)), max(map(max, rows))
        maps[name] = base64.b64encode(bytes(round((v - low) / (top - low) * 255) for row in rows for v in row)).decode()
(ROOT / "web/terrain.js").write_text("/* Written by scripts/terrain.py from the thesis' two real scalograms (MIT-BIH AF Database). Front row first: the highest frequencies. */\n"
    f'window.TERRAIN = {{ wide: {WIDE}, high: {HIGH}, normal: "{maps["normal"]}", af: "{maps["af"]}" }};\n')
