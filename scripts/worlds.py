#!/usr/bin/env python3
"""Puts the 3D portfolio into one folder that opens with a double click: python3 scripts/worlds.py [folder].
index.html is the way in; every chapter is a page of its own, and the page version sits in page/.
"docs" as the folder is the website: scripts/build-web.sh calls it that way, and after a change in web/world/ alone it is enough by itself."""
import base64, hashlib, pathlib, shutil, subprocess, sys
SITE = "https://buendjo777.github.io/Life_Desk_App/"
root = pathlib.Path(__file__).resolve().parent.parent; src = root / "web/world"; out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else root / "previews/portfolio"; (out / "pack").mkdir(parents=True, exist_ok=True)
read = lambda n: (src / n).read_text(encoding="utf8"); used = set()
# Every file is asked for by its contents too, so a browser never mixes the scripts of two versions.
stamp = lambda f: f"{f}?v={hashlib.sha256((out / f if f == 'picture.js' else src / f).read_bytes()).hexdigest()[:8]}"
# A chapter that breaks tells the way in, which then opens the page version. Search engines keep to the way in.
FIRST = '<meta name="robots" content="noindex"><script>onerror=onunhandledrejection=()=>{if(parent!==window)parent.postMessage({broke:1},"*")}</script>'
def page(name, title, css, body, packs, scripts, start=""):
    packs = [p for p in packs if (src / f"pack/{p}.js").exists()]; used.update(f"pack/{p}.js" for p in packs); used.update(f"{s}.js" for s in scripts)
    tags = "".join(f'<script src="{stamp(s + ".js")}"></script>\n' for s in [*(f"pack/{p}" for p in packs), *scripts]) + (f"<script>{start}</script>\n" if start else "")
    (out / f"{name}.html").write_text(f'<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><title>{title}</title>{FIRST}\n<style>\n{css}</style></head><body>\n{body}\n{tags}</body></html>\n', encoding="utf8")
def room(name, title, text, skies, models, scripts, start): page(name, title, read("world.css"), f'<canvas id="view" tabindex="-1" role="img" aria-label="{text}"></canvas>', ["surfaces", *("sky-" + k for k in skies.split()), f"light-{name}", *("m-" + m for m in models.split())], ["engine", "house", "books", "place", *scripts], f"Place({start});")
page("opening", "José Alberto Buendía", read("opening.css"), read("opening.html"), ["surfaces", "sky-studio"], ["engine", "opening"])
room("lab", "ICAI projects", "A lab with five working projects", "town town-night", "metal_stool_01 steel_frame_shelves_01 metal_tool_chest retro_multimeter wall_clock desk_lamp_arm_01 pachira_aquatica_01 modern_arm_chair_01", ["dives", "bench", "vehicle", "flights", "lab"], "LAB")
room("study", "AI literacy", "A study at night with a machine that checks emails in three steps", "sea city", "modern_wooden_cabinet mid_century_lounge_chair steel_frame_shelves_01 pachira_aquatica_01 wall_clock desk_lamp_arm_01 modern_ceiling_lamp_01 potted_plant_04 stationery_supplies", ["agents", "study"], "STUDY")
room("room", "About me", "A bedroom full of sports things and medals", "forest forest-night", "modern_wooden_cabinet modern_arm_chair_01 pachira_aquatica_01 steel_frame_shelves_01 modern_ceiling_lamp_01 wall_clock potted_plant_04 desk_lamp_arm_01 stationery_supplies", ["room"], "ROOM")
picture = "data:image/jpeg;base64," + base64.b64encode((root / "about/thesis/scalogram-afib.jpg").read_bytes()).decode(); (out / "picture.js").write_text(f'window.PICTURE="{picture}";\n', encoding="utf8")
page("thesis", "Thesis", read("zoom.css"), read("zoom.html").replace('<script src="picture.js"></script>', ""), ["surfaces", "sky-sunset", "light-ward", "m-patient", "m-wheelchair_01", "m-pachira_aquatica_01"], ["rounds", "engine", "patient", "ward", "zoom"], "")
t = (out / "thesis.html").read_text(encoding="utf8"); (out / "thesis.html").write_text(t.replace('<script src="rounds.js', f'<script src="{stamp("picture.js")}"></script>\n<script src="rounds.js', 1), encoding="utf8")
for f in used: shutil.copyfile(src / f, out / f)
# The way in, its pictures, the picture a shared link shows, and the page version beside it.
for f in ("shell.js", "shell.css", "share.jpg"): shutil.copyfile(src / f, out / f)
shutil.copytree(src / "shots", out / "shots", dirs_exist_ok=True)
(out / "index.html").write_text(read("shell.html").replace('"shell.css"', f'"{stamp("shell.css")}"').replace('"shell.js"', f'"{stamp("shell.js")}"'), encoding="utf8")
subprocess.run([sys.executable, root / "scripts/web-words.py", root / "about/story.json", out / "index.html", SITE, "beside a wearable sensor that comes apart into its layers"], check=True)
if out.resolve() != root / "docs": shutil.copytree(root / "docs/page", out / "page", dirs_exist_ok=True)
shutil.copyfile(out / "page/icon.png", out / "icon.png")
print("built", *sorted(p.name for p in out.glob("*.html")), f"{sum(p.stat().st_size for p in out.rglob('*') if p.is_file()) / 1e6:.1f} MB")
