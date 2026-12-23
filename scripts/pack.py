#!/usr/bin/env python3
"""Shrinks free Poly Haven assets (CC0) for the 3D scenes: python3 -I scripts/pack.py <folder with the downloads> [names, to pack only those]
Writes web/world/pack/*.js. Models keep their shape and get two pictures: colour, and relief with shine.
Surfaces are stored as a ratio to their average colour, so one scan of oak can be tinted into any wood."""
import base64, io, json, pathlib, sys
import numpy as np
from PIL import Image
RAW = pathlib.Path(sys.argv[1]); OUT = pathlib.Path(__file__).resolve().parent.parent / "web/world/pack"; OUT.mkdir(exist_ok=True); ONLY = set(sys.argv[2:]); wanted = lambda name: not ONLY or name in ONLY
lin = lambda a: (a / 255.0) ** 2.2
def data(im, kind, q): b = io.BytesIO(); im.save(b, kind, quality=q, **({"subsampling": 0} if kind == "JPEG" else {"method": 6})); return f"data:image/{kind.lower()};base64," + base64.b64encode(b.getvalue()).decode()
def write(name, value): p = OUT / f"{name}.js"; p.write_text(f"(window.PACK ||= {{}})[{json.dumps(name)}] = {json.dumps(value, separators=(',', ':'))};\n", encoding="utf8"); print(name, p.stat().st_size // 1024, "KB")

# ---- Surfaces: colour ratio, and relief x, relief y, shine around its average.
SURF = {"planks": ("laminate_floor_02", 1024, 2.0), "wood": ("oak_veneer_01", 1024, 1.0), "plaster": ("white_plaster_02", 512, 2.0), "cloth": ("rough_linen", 1024, 0.35), "stone": ("brushed_concrete", 1024, 2.0), "paving": ("pavement_02", 1024, 2.0)}
out = {}
for name, (folder, n, metres) in SURF.items() if wanted("surfaces") else ():
    im = lambda f: Image.open(RAW / folder / f).convert("RGB").resize((n, n), Image.LANCZOS)
    c = lin(np.asarray(im("Diffuse.jpg"), float)); c = np.sqrt(np.clip((c / c.mean((0, 1))) ** (0.1 if name == 'plaster' else 1), 0, 4) / 4) * 255; nor = np.asarray(im("nor_gl.jpg"), float); r = np.asarray(im("Rough.jpg"), float)[..., 0]
    if name in ("wood", "planks") and np.abs(np.diff(c, axis=0)).mean() < np.abs(np.diff(c, axis=1)).mean():  # the grain has to run sideways
        c, r = np.rot90(c), np.rot90(r); nor = np.rot90(nor); nor = np.dstack([255 - nor[..., 1], nor[..., 0], nor[..., 2]])
    out[name] = {"c": data(Image.fromarray(c.astype("uint8")), "WEBP", 78), "n": data(Image.fromarray(np.dstack([nor[..., 0], nor[..., 1], np.clip(r - r.mean() + 127.5, 0, 255)]).astype("uint8")), "JPEG", 80), "size": metres}
if out: write("surfaces", out)

# ---- Skies. The night one is made by night.py.
for name, folder in {"sunset": "the_sky_is_on_fire", "sea": "venice_sunset"}.items():
    if not wanted("sky-" + name): continue
    Image.MAX_IMAGE_PIXELS = None; write("sky-" + name, data(Image.open(RAW / folder / "sky.jpg").convert("RGB").resize((4096, 2048), Image.LANCZOS), "WEBP", 74))
def hdr(path):
    b = path.read_bytes(); i = b.index(b"\n\n") + 2; j = b.index(b"\n", i); h, w = int(b[i:j].split()[1]), int(b[i:j].split()[3]); p = j + 1; o = np.zeros((h, w, 4), "uint8")
    for y in range(h):
        p += 4
        for ch in range(4):
            x = 0
            while x < w:
                k = b[p]; p += 1
                if k > 128: o[y, x:x + k - 128, ch] = b[p]; p += 1; x += k - 128
                else: o[y, x:x + k, ch] = np.frombuffer(b, "uint8", k, p); p += k; x += k
    return o[..., :3] * np.exp2(o[..., 3:].astype(float) - 136)
if wanted("sky-studio"): c = hdr(RAW / "studio_small_09/sky.hdr"); c = c / (1 + c.max(2, keepdims=True)); write("sky-studio", data(Image.fromarray((np.clip(c, 0, 1) ** (1 / 2.2) * 255).astype("uint8")), "WEBP", 88))

def once(parts):  # A picture used by several parts is stored once; the others point to the first part that has it.
    for k in "cr":
        seen = {}
        for i, p in enumerate(parts):
            if p[k] in seen: p[k] = seen[p[k]]
            else: seen[p[k]] = i
    return parts


# The pens in this scan lie in rows, as in a catalogue. Here five stand in the cup, leaning on its rim, and the rest lie on the desk.
def tidy(part, P, N):
    lo, hi = P.min(0), P.max(0); standing = {"pen_red": (0.2, 1), "pencil_new_a": (1.55, -1), "pencil_new_b": (2.75, -1), "pencil_used": (3.95, -1), "pen_blue": (5.2, 1)}; flat = {"pen_fancy": (0.112, 0.03, 0.55), "pencil_old": (0.09, -0.024, -0.3), "eraser": (-0.082, 0.034, 0.5)}
    if part in standing:  # the angle round the cup, and which end is down: pens on their tip, pencils with the tip up
        a, way = standing[part]; out = np.array([np.cos(a), 0, np.sin(a)]); foot = out * 0.010 + [0, 0.0095, 0]; up = out * 0.0335 + [0, 0.0835, 0] - foot; up /= np.linalg.norm(up); x = up * way; z = np.cross(x, [0.0, 0, 1]) if abs(x[2]) < 0.9 else np.cross(x, [1.0, 0, 0]); z /= np.linalg.norm(z); R = np.stack([x, np.cross(z, x), z]); return (P - [lo[0] if way > 0 else hi[0], 0, 0]) @ R + foot, N @ R
    if part in flat: x, z, a = flat[part]; R = np.array([[np.cos(a), 0, -np.sin(a)], [0, 1, 0], [np.sin(a), 0, np.cos(a)]]); return (P - [0, lo[1], 0]) @ R + [x, 0, z], N @ R
    return P - [0, lo[1], 0], N


# ---- Models. size of pictures, and a filter on the name of the part.
KIND = {5126: "f4", 5123: "u2", 5125: "u4", 5121: "u1", 5122: "i2", 5120: "i1"}; WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
MODELS = {"desk_lamp_arm_01": 1024, "potted_plant_04": 512, "modern_arm_chair_01": 1024, "modern_wooden_cabinet": 1024, "modern_ceiling_lamp_01": 512, "stationery_supplies": 512, "wall_clock": 512, "pachira_aquatica_01": 1024, "retro_multimeter": 512, "metal_tool_chest": 1024, "steel_frame_shelves_01": 512, "metal_stool_01": 1024, "wheelchair_01": 512, "mid_century_lounge_chair": 1024}
for name, size in MODELS.items():
    if not wanted(name): continue
    d = RAW / name; g = json.loads((d / f"{name}.gltf").read_text()); bins = [(d / b["uri"]).read_bytes() for b in g["buffers"]]; parts = {}
    def acc(i):
        a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]; k = np.dtype("<" + KIND[a["componentType"]]); w = WIDE[a["type"]]; st = v.get("byteStride", k.itemsize * w); off = v.get("byteOffset", 0) + a.get("byteOffset", 0); raw = np.frombuffer(bins[v["buffer"]], "u1", a["count"] * st - (st - k.itemsize * w), off)
        return np.lib.stride_tricks.as_strided(raw, (a["count"], k.itemsize * w), (st, 1)).copy().view(k).reshape(a["count"], w).astype(float)
    def walk(i, M):
        n = g["nodes"][i]; L = np.eye(4)
        if "matrix" in n: L = np.array(n["matrix"], float).reshape(4, 4).T
        else:
            x, y, z, w = n.get("rotation", [0, 0, 0, 1]); R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]); L[:3, :3] = R * np.array(n.get("scale", [1, 1, 1])); L[:3, 3] = n.get("translation", [0, 0, 0])
        M = M @ L
        if "mesh" in n:
            for pr in g["meshes"][n["mesh"]]["primitives"]:
                a = pr["attributes"]; P = acc(a["POSITION"]) @ M[:3, :3].T + M[:3, 3]; N = acc(a["NORMAL"]) @ np.linalg.inv(M[:3, :3]); N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
                if name == "stationery_supplies": P, N = tidy(n["name"].removeprefix(name + "_"), acc(a["POSITION"]), N)
                parts.setdefault((n.get("name", "?") if name.startswith("pachira") else "", pr.get("material", 0)), []).append((P, N, acc(a["TEXCOORD_0"]), acc(pr["indices"])[:, 0].astype(int)))
        for c in n.get("children", []): walk(c, M)
    for r in g["scenes"][g.get("scene", 0)]["nodes"]: walk(r, np.diag([0.1, 0.1, 0.1, 1.0]) if name == 'steel_frame_shelves_01' else np.eye(4))
    if name.startswith("pachira"):
        tall = {}; [tall.setdefault(k[0], []).append(max(p[0][:, 1].max() - p[0][:, 1].min() for p in v)) for k, v in parts.items()]; best = max(tall, key=lambda k: max(tall[k])); parts = {k: v for k, v in parts.items() if k[0] == best}
    out = []; tris = 0; every = np.concatenate([p[0] for v in parts.values() for p in v]); mid = (every.min(0) + every.max(0)) / 2; mid[1] = every[:, 1].min()
    for (_, mi), ps in parts.items():
        base = 0; P, N, U, I = [], [], [], []
        for p, n, u, i in ps: P.append(p); N.append(n); U.append(u); I.append(i + base); base += len(p)
        P = np.concatenate(P) - mid; N, U, I = map(np.concatenate, (N, U, I)); m = g["materials"][mi]; pb = m.get("pbrMetallicRoughness", {}); tex = lambda t: Image.open(d / g["images"][g["textures"][t["index"]]["source"]]["uri"]); clear = "baseColorTexture" not in pb; col = Image.new("RGB", (8, 8), tuple(int(255 * v ** (1 / 2.2)) for v in pb.get("baseColorFactor", [1, 1, 1, 1])[:3])) if clear else tex(pb["baseColorTexture"]); alpha = col.getchannel("A") if "A" in col.getbands() else None
        fit = lambda im, mode: np.asarray(im.convert(mode).resize((size, size), Image.LANCZOS), float); c = fit(col, "RGB"); arm = fit(tex(pb["metallicRoughnessTexture"]), "RGB") if "metallicRoughnessTexture" in pb else np.dstack([np.full((size, size), v) for v in (255, 128, 0)]); nor = fit(tex(m["normalTexture"]), "RGB") if "normalTexture" in m else np.dstack([np.full((size, size), v) for v in (128, 128, 255)])
        c = c * (arm[..., :1] / 255) ** 0.45; pic = Image.fromarray(np.clip(c, 0, 255).astype("uint8"))
        if alpha and np.asarray(alpha).min() < 128: pic.putalpha(alpha.resize((size, size), Image.LANCZOS))
        x = np.clip((U[:, 0] % 1) * size, 0, size - 1).astype(int); y = np.clip((U[:, 1] % 1) * size, 0, size - 1).astype(int); lo, hi = P.min(0), P.max(0); U = U.copy(); U[:, 1] = 1 - U[:, 1]; ul, uh = U.min(0), U.max(0) + 1e-6; q = lambda a, l, h, k, t: np.round((a - l) / np.maximum(h - l, 1e-9) * k).astype(t).tobytes(); big = len(P) > 65535; tris += len(I) // 3
        out.append({"glass": bool(m.get("alphaMode") == "BLEND" and clear or "KHR_materials_transmission" in m.get("extensions", {})), "n": len(P), "lo": lo.round(5).tolist(), "hi": hi.round(5).tolist(), "ul": ul.round(5).tolist(), "uh": uh.round(5).tolist(), "big": big, "c": data(pic, "WEBP", 80), "r": data(Image.fromarray(np.dstack([nor[..., 0], nor[..., 1], arm[..., 1]]).astype("uint8")), "JPEG", 78),
                    "d": base64.b64encode(q(P, lo, hi, 65535, "<u2") + q(U, ul, uh, 65535, "<u2") + np.round(N * 127).astype("i1").tobytes() + arm[y, x, 2].astype("u1").tobytes() + c[y, x].astype("u1").tobytes() + I.astype("<u4" if big else "<u2").tobytes()).decode()})
    print(f"  {tris} triangles, {(every.max(0) - every.min(0)).round(2).tolist()} m"); write("m-" + name, once(out))
