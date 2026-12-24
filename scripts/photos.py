"""Turns the pictures from scripts/photos.mjs (previews/photos/) into the files of the page version: web/photos/ and web/photos.js.
   python3 scripts/photos.py [bench course lab study room film device words]     nothing named: all of them"""
import json, pathlib, re, subprocess, sys
import numpy as np
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW, OUT, LIST = ROOT / "previews/photos", ROOT / "web/photos", ROOT / "web/photos.js"
OUT.mkdir(parents=True, exist_ok=True)
KNOWN = json.loads(LIST.read_text().split("=", 1)[1].rstrip().rstrip(";")) if LIST.exists() else {}
SCHEMES = ("light", "dark")


def save(im, name, quality=68):
    im.convert("RGB").save(OUT / f"{name}.avif", quality=quality, speed=4)


def note(*names):
    """What the camera wrote down: the first of these files that exists for each part."""
    return {k: v for n in names if (p := RAW / f"{n}.json").exists() for k, v in json.loads(p.read_text()).items()}


def sheet(name, scheme, n, quality=60, scale=1.0):
    """n small pictures of the same spot on one sheet, as square as it gets. Returns how many stand in a row."""
    ims = [Image.open(RAW / f"{name}-{i:02d}-{scheme}.png").convert("RGB") for i in range(n)]
    w, h = (round(v * scale) for v in ims[0].size)
    across = min(range(1, n + 1), key=lambda a: abs(a * w - -(-n // a) * h) + (a * -(-n // a) - n) * 40)
    out = Image.new("RGB", (across * w, -(-n // across) * h))
    for i, im in enumerate(ims):
        out.paste(im.resize((w, h), Image.LANCZOS) if scale != 1 else im, (i % across * w, i // across * h))
    save(out, f"{name}-{scheme}", quality)
    return across


def bench():
    """The bench in one piece: eight pictures that overlap, faded into each other, then cut into upright strips that load one by one."""
    x0, x1, top, low, cut = -3.2, 3.2, 1.45, -0.55, 0.8  # in metres
    for scheme in SCHEMES:
        k = note(*[f"bench-{p}-{scheme}" for p in ("whole", "hand", "box", "door")])
        M, tw, th = k["M"], k["tw"], k["th"]
        X0, Y0 = round(k["xs"][0] * M - tw / 2), round(-k["ys"][0] * M - th / 2)
        w, h = round(k["xs"][-1] * M + tw / 2) - X0, round(-k["ys"][-1] * M + th / 2) - Y0
        total, weight = np.zeros((h, w, 3), np.float32), np.zeros((h, w, 1), np.float32)
        ramp = lambda n, e: np.minimum(1, np.minimum(np.arange(n) + 1, np.arange(n)[::-1] + 1) / e).astype(np.float32)
        for r, y in enumerate(k["ys"]):
            for c, x in enumerate(k["xs"]):
                im = np.asarray(Image.open(RAW / f"bench-{r}{c}-{scheme}.png").convert("RGB").resize((tw, th)), np.float32)
                a = (ramp(th, 200)[:, None] * ramp(tw, 200)[None, :])[..., None]
                X, Y = round(x * M - tw / 2) - X0, round(-y * M - th / 2) - Y0
                total[Y:Y + th, X:X + tw] += im * a
                weight[Y:Y + th, X:X + tw] += a
        whole = Image.fromarray((total / weight).round().astype(np.uint8)).crop((round(x0 * M) - X0, round(-top * M) - Y0, round(x1 * M) - X0, round(-low * M) - Y0))
        n = round((x1 - x0) / cut)
        for i in range(n):
            save(whole.crop((round(i * cut * M), 0, round((i + 1) * cut * M), whole.height)), f"bench-{i}-{scheme}")
        half = whole.resize((whole.width // 2, whole.height // 2), Image.LANCZOS)
        for i in range(n // 2):
            save(half.crop((round(i * cut * M), 0, round((i + 1) * cut * M), half.height)), f"bench-s{i}-{scheme}")
        # Where things are, in metres from the left and from the top of the whole picture.
        spot = lambda p: [round(k["at"][0] + (p[0] - tw / 2) / M - x0, 4), round(top - k["at"][1] + (p[1] - th / 2) / M, 4)]
        rows = {n: sheet(n, scheme, k[n]["n"]) for n in ("hand", "door", "spin")} | {"box": sheet("box", scheme, len(k["box"]))}
        moves = {n: {"x": round(k[n]["at"][0] - k[n]["w"] / 2 - x0, 4), "y": round(top - k[n]["at"][1] - k[n]["h"] / 2, 4), "w": k[n]["w"], "h": k[n]["h"], "n": k[n]["n"], "row": rows[n]} for n in ("hand", "door", "spin")}
        KNOWN["bench"] = {"w": x1 - x0, "h": top - low, "cut": cut, "spots": {n: [spot(p) for p in ps] for n, ps in k["spots"].items()}, "moves": moves,
                          "box": {"x": [round(x - 0.17 - x0, 4) for x in k["box"]], "y": round(top - 0.09 - 0.15, 4), "w": 0.34, "h": 0.3, "n": len(k["box"]), "row": rows["box"]}}


def picture(name, scheme, wide=2000):
    """One photograph, at full size and at half size for small screens."""
    im = Image.open(RAW / f"{name}-{scheme}.png").convert("RGB")
    for end, w, q in (("", wide, 64), ("-s", wide // 2, 60)):
        save(im.resize((w, round(im.height * w / im.width)), Image.LANCZOS), f"{name}{end}-{scheme}", q)


def pictures(*names):
    for name in names:
        for scheme in SCHEMES:
            if (RAW / f"{name}-{scheme}.png").exists():
                picture(name, scheme)


def clips(notes, *names):
    """The short films: small enough to load on a press. A key picture at each mark, which is where the page jumps to.
    Chess has 33 marks and is played in order, so it goes without."""
    found = {k: v for scheme in SCHEMES for f in RAW.glob(f"{notes}-*-{scheme}.json") for k, v in json.loads(f.read_text()).items()}
    for name in names:
        for scheme in SCHEMES:
            if (raw := RAW / f"{name}-{scheme}.mp4").exists():
                keys = ",".join(str(t) for _, t in found[name]["marks"]) if name in found and name != "chess" else "0"
                subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-vf", f"scale={1080 if name == 'chess' else 1440}:-2:flags=lanczos", "-c:v", "libx264", "-preset", "slow", "-crf", "21", "-x264-params", "chroma-qp-offset=-4", "-g", "240", "-force_key_frames", keys, "-pix_fmt", "yuv420p", "-color_primaries", "bt709", "-color_trc", "iec61966-2-1", "-colorspace", "bt709", "-movflags", "+faststart", "-an", OUT / f"{name}-{scheme}.mp4"], check=True)
        if name in found:
            KNOWN.setdefault("clips", {})[name] = {k: found[name][k] for k in ("marks", "says")}


def course():
    """The course, and the vehicle cut out of its pictures: once on black and once on grey gives its outline, and the bare floor gives its shadow."""
    pictures("course")
    k = note("course-floor-dark", "course-floor-light")
    KNOWN["course"] = {"eye": k["eye"], "to": k["to"], "fov": k["fov"], "tv": [[round(x / k["tw"], 5), round(y / k["th"], 5)] for x, y in k["tv"]], "tall": k["th"]}
    load = lambda name: np.asarray(Image.open(RAW / f"{name}.png").convert("RGB"), np.float32)
    for kind in ("up", "down"):
        for scheme in SCHEMES:
            if not (RAW / f"course-{kind}-{scheme}.json").exists():
                continue
            c = json.loads((RAW / f"course-{kind}-{scheme}.json").read_text())[kind]
            floor, cells, size = load(f"car-{kind}-floor-{scheme}"), [], 0.8
            w, h = round(c["w"] * size), round(c["h"] * size)
            for i in range(len(c["leans"]) * c["n"]):
                on, black, grey = (load(f"car-{kind}-{i:03d}-{b}") for b in (f"on-{scheme}", "black-dark", "grey-dark"))
                b0, g0 = black[:6].mean((0, 1)), grey[:6].mean((0, 1))
                solid = np.clip(1 - ((grey - black) / (g0 - b0)).mean(2), 0, 1)
                solid[solid < 0.04] = 0
                shade = 1 - np.clip((on.sum(2) + 6) / (floor.sum(2) + 6), 0, 1)
                shade = np.asarray(Image.fromarray((np.where(solid > 0.02, 0, np.where(shade < 0.05, 0, shade)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.4)), np.float32) / 255
                shade *= 1 - solid
                alpha = solid + shade
                own = np.where(solid[..., None] > 0.02, np.clip((on - floor * (1 - solid[..., None])) / np.maximum(solid, 0.02)[..., None], 0, 255), 0)
                colour = own * solid[..., None] / np.maximum(alpha, 1e-3)[..., None]
                cells.append(Image.fromarray(np.dstack([colour, alpha * 255]).round().astype(np.uint8), "RGBA").resize((w, h), Image.LANCZOS))
            across = max(1, round((len(cells) * h / w) ** 0.5))
            sheet = Image.new("RGBA", (across * w, -(-len(cells) // across) * h))
            for i, cell in enumerate(cells):
                sheet.paste(cell, (i % across * w, i // across * h))
            sheet.save(OUT / f"car-{kind}-{scheme}.avif", quality=62, speed=4)
            KNOWN["course"][kind] = {"leans": c["leans"], "n": c["n"], "w": w, "h": h, "foot": round(c["foot"] * size), "row": across, "scale": size}


def books(list_, tw=2224, th=1390):
    """The books of a shelf and where they stand, as shares of the picture."""
    return [{k: b[k] for k in ("title", "by", "year", "about", "link") if b.get(k)} | {"at": [round(v, 4) for v in (b["x0"] / tw, b["y0"] / th, b["x1"] / tw, b["y1"] / th)]} for b in list_ if b["x1"] > 0 and b["x0"] < tw and b["y0"] < th]


def lab():
    pictures("subjects")
    KNOWN["subjects"] = books(note("lab-all-dark", "lab-all-light")["subjects"])


def study():
    pictures("trick", "night", "tests", "roles")
    clips("study", "trick0", "trick1", "trick2", "trick3", "tests", "night")


def room():
    pictures("bedroom", "rowing", "medals", "trophies", "sports", "pi", "giving", "stories", "chess", "board", "globe")
    clips("room", "kickflip", "ski", "putt", "football", "hi", "chess", "board", "globe")
    k = note("room-stills-dark", "room-stills-light")
    KNOWN["stories"] = books(k["stories"])
    # Each medal: what it is for, and a ring around it.
    KNOWN["medals"] = {"chips": k["chips"], "at": [[next(i for i, (_, say) in enumerate(k["chips"]) if say == s), round(a[0] / 2224, 4), round(a[1] / 1390, 4)] for s, a, *_ in k["medals"]]}


def frames(folder, files, size, quality):
    (OUT / folder).mkdir(exist_ok=True)
    for name, raw in files:
        Image.open(raw).convert("RGB").resize(size, Image.LANCZOS).save(OUT / folder / f"{name}.avif", quality=quality, speed=5)


def film():
    files = sorted(RAW.glob("film-*.png"))
    frames("film", [(f.stem[5:], f) for f in files], (1600, 900), 52)
    KNOWN["film"] = len(files)


def device():
    for kind, size in (("wide", (1600, 1000)), ("tall", (780, 1240))):
        for scheme in SCHEMES:
            frames("device", [(f.stem[7:], f) for f in sorted(RAW.glob(f"device-{kind}-[0-9][0-9]-{scheme}.png"))], size, 54)
    k = note("device-wide-dark", "device-tall-dark")
    line = lambda d: [round(float(v), 1) for v in re.findall(r"[-\d.]+", d)[:2]]
    KNOWN["device"] = {kind: {"n": k[kind]["n"], "at": [[round(line(d)[0] / k[kind]["w"], 4), round(line(d)[1] / k[kind]["h"], 4)] for d in k[kind]["lines"]]} for kind in ("wide", "tall") if kind in k}


def words():
    """The words of the 3D rooms, for the page. Nobody types them twice."""
    text = json.dumps(json.loads((RAW / "words.json").read_text()), ensure_ascii=False, separators=(",", ":"))
    (ROOT / "web/rooms.js").write_text("/* Written by scripts/photos.py from the 3D rooms: change the words there. */\nwindow.ROOMS = " + text + ";\n")


if __name__ == "__main__":
    for name in sys.argv[1:] or ["bench", "course", "lab", "study", "room", "film", "device", "words"]:
        KNOWN = json.loads(LIST.read_text().split("=", 1)[1].rstrip().rstrip(";")) if LIST.exists() else {}
        before = json.dumps(KNOWN)
        globals()[name]()
        if json.dumps(KNOWN) != before:
            LIST.write_text("window.PHOTOS = " + json.dumps(KNOWN, ensure_ascii=False, separators=(",", ":")) + ";\n")
        print(name, f"{sum(f.stat().st_size for f in OUT.rglob('*') if f.is_file()) / 1e6:.1f} MB in web/photos")
