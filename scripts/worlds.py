#!/usr/bin/env python3
"""Puts the 3D portfolio into one folder that opens with a double click: python3 scripts/worlds.py [folder].
index.html is the way in; every chapter is a page of its own, and the page version sits in page/."""
import base64, pathlib, shutil, sys
root = pathlib.Path(__file__).resolve().parent.parent; src = root / "web/world"; out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else root / "previews/portfolio"; (out / "pack").mkdir(parents=True, exist_ok=True)
read = lambda n: (src / n).read_text(encoding="utf8"); used = set()
def page(name, title, css, body, packs, scripts, start=""):
    packs = [p for p in packs if (src / f"pack/{p}.js").exists()]; used.update(f"pack/{p}.js" for p in packs); used.update(f"{s}.js" for s in scripts)
    tags = "".join(f'<script src="{s}.js"></script>\n' for s in [*(f"pack/{p}" for p in packs), *scripts]) + (f"<script>{start}</script>\n" if start else "")
    (out / f"{name}.html").write_text(f'<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><title>{title}</title>\n<style>\n{css}</style></head><body>\n{body}\n{tags}</body></html>\n', encoding="utf8")
def room(name, title, text, models, scripts, start): page(name, title, read("world.css"), f'<canvas id="view" tabindex="-1" role="img" aria-label="{text}"></canvas>', ["surfaces", "sky-sea", "sky-city", f"light-{name}", *("m-" + m for m in models.split())], ["engine", "house", "place", *scripts], f"Place({start});")
page("opening", "José Alberto Buendía", read("opening.css"), read("opening.html"), ["surfaces", "sky-studio"], ["engine", "opening"])
room("lab", "ICAI projects", "A lab bench with four working machines", "metal_stool_01 steel_frame_shelves_01 metal_tool_chest retro_multimeter wall_clock desk_lamp_arm_01 pachira_aquatica_01 modern_arm_chair_01", ["dives", "lab"], "LAB")
room("study", "AI literacy", "A study at night with a machine that checks emails in three steps", "modern_wooden_cabinet mid_century_lounge_chair steel_frame_shelves_01 pachira_aquatica_01 wall_clock desk_lamp_arm_01 modern_ceiling_lamp_01 potted_plant_04 stationery_supplies", ["study"], "STUDY")
room("room", "Outside the lab", "A bedroom full of sports things and medals", "modern_wooden_cabinet modern_arm_chair_01 pachira_aquatica_01 steel_frame_shelves_01 modern_ceiling_lamp_01 wall_clock potted_plant_04 desk_lamp_arm_01 stationery_supplies", ["room"], "ROOM")
picture = "data:image/jpeg;base64," + base64.b64encode((root / "about/thesis/scalogram-afib.jpg").read_bytes()).decode(); (out / "picture.js").write_text(f'window.PICTURE="{picture}";\n', encoding="utf8")
page("thesis", "Thesis", read("zoom.css"), read("zoom.html").replace('<script src="picture.js"></script>', ""), ["surfaces", "sky-sunset", "sky-studio", "m-wheelchair_01", "m-pachira_aquatica_01"], ["rounds", "engine", "ward", "zoom"], "")
t = (out / "thesis.html").read_text(encoding="utf8"); (out / "thesis.html").write_text(t.replace('<script src="rounds.js">', '<script src="picture.js"></script>\n<script src="rounds.js">', 1), encoding="utf8")
for f in used: shutil.copyfile(src / f, out / f)
if (src / "shell.js").exists():
    for f in ("shell.js", "shell.css"): shutil.copyfile(src / f, out / f)
    (out / "index.html").write_text(read("shell.html"), encoding="utf8"); shutil.copytree(src / "shots", out / "shots", dirs_exist_ok=True) if (src / "shots").exists() else None
    if (root / "docs/index.html").exists(): shutil.copytree(root / "docs", out / "page", dirs_exist_ok=True)
print("built", *sorted(p.name for p in out.glob("*.html")), f"{sum(p.stat().st_size for p in out.rglob('*') if p.is_file()) / 1e6:.1f} MB")
