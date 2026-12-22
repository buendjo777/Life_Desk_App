#!/usr/bin/env python3
"""Puts each 3D scene from web/world into one file you can open: python3 scripts/worlds.py [folder]."""
import base64, pathlib, sys
root = pathlib.Path(__file__).resolve().parent.parent; src = root / "web/world"; out = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else root / "previews"; out.mkdir(exist_ok=True)
read = lambda n: (src / n).read_text(encoding="utf8")
page = lambda title, css, body, js: f'<!DOCTYPE html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><title>{title}</title>\n<style>\n{css}</style></head><body>\n{body}\n<script>\n{js}\n</script></body></html>\n'
view = lambda text: f'<canvas id="view" tabindex="-1" role="img" aria-label="{text}"></canvas>'
if (src / "lab.js").exists(): (out / "lab.html").write_text(page("The lab", read("world.css"), view("A lab bench with four working machines"), read("engine.js") + read("dives.js") + read("place.js") + read("lab.js") + "Place(LAB);"), encoding="utf8")
if (src / "room.js").exists(): (out / "bedroom.html").write_text(page("My room", read("world.css"), view("A bedroom full of sports things and medals"), read("engine.js") + read("place.js") + read("room.js") + "Place(ROOM);"), encoding="utf8")
if (src / "zoom.js").exists():
    picture = "data:image/jpeg;base64," + base64.b64encode((root / "about/thesis/scalogram-afib.jpg").read_bytes()).decode()
    (out / "thesis-zoom.html").write_text(page("The thesis", read("zoom.css"), read("zoom.html"), f'window.PICTURE="{picture}";\n' + read("rounds.js") + read("engine.js") + read("ward.js") + read("zoom.js")), encoding="utf8")
print("built", *sorted(p.name for p in out.glob("*.html")))
