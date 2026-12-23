#!/usr/bin/env python3
"""Writes the story's words into the built page itself, for whoever does not run its JavaScript.

    web-words.py about/story.json docs/index.html https://address/ ["what the shared picture shows beside his name"]

In <head>: the title and what a shared link shows. In <noscript>: the whole story as plain headings, text and links.
Both come from about/story.json, so they cannot drift from the page.
"""
import html
import json
import re
import sys

story_file, page_file, site = sys.argv[1:4]
shows = sys.argv[4] if len(sys.argv) > 4 else "above the trace of a heartbeat"
story = json.load(open(story_file, encoding="utf-8"))
opening, thesis, icai, desk, tutoring, after = (story[key] for key in ("opening", "thesis", "icai", "desk", "tutoring", "next"))


def safe(text):
    return html.escape(re.sub(r"\s+", " ", str(text)).strip())


def tag(name, text):
    return f"<{name}>{safe(text)}</{name}>"


def many(items):
    return "<ul>" + "".join(tag("li", item) for item in items) + "</ul>"


def figure(f):
    unit = f.get("unit", "")
    return f"{f['value']}{' ' if unit[:1].isalpha() else ''}{unit}: {f['caption']}"


def link(label, url):
    # The same rule as the page: https, or mailto with one plain address.
    assert re.fullmatch(r"https://\S+|mailto:[\w.%+-]+@[\w.-]+", url), f"not a plain link: {url}"
    return f'<p><a href="{html.escape(url)}">{safe(label)}</a></p>'


def head():
    title, line, image = story["title"], opening["line"], site + "share.jpg"
    parts = [tag("title", title), f'<link rel="canonical" href="{site}">', f'<meta name="description" content="{safe(line)}">']
    for key, value in (("type", "website"), ("site_name", story["name"]), ("title", title), ("description", line), ("url", site),
                       ("image", image), ("image:width", 1200), ("image:height", 630), ("image:alt", f"{story['name']}, {shows}")):
        parts.append(f'<meta property="og:{key}" content="{safe(value)}">')
    parts.append('<meta name="twitter:card" content="summary_large_image">')
    return "\n".join(parts)


def plain():
    parts = [tag("h1", story["name"]), tag("p", opening["line"]), tag("p", opening["degree"]),
             tag("h2", opening["livedTitle"]), many(f"{p['place']}, {p['caption']}: {p['value']} {p.get('unit', '')}" for p in opening["lived"]),
             tag("h2", opening["languagesTitle"]), many(f"{l['name']}: {l['level']}" for l in opening["languages"])]

    parts += [tag("h2", thesis["headline"]), tag("p", thesis["context"]), many(map(figure, thesis["figures"])), tag("p", thesis["finding"])]
    parts.append(many(f"{s['title']}: {s['detail']}" for s in thesis["stations"]))
    parts += [tag("p", thesis["transform"]["caption"]), tag("p", thesis["generator"]["finding"])]
    trial = thesis["classifier"]
    parts += [tag("p", trial["caption"]), many(f"{m['name']}: {m['real']:.3f} ({trial['real'].lower()}), {m['synthetic']:.3f} ({trial['synthetic'].lower()})" for m in trial["metrics"])]
    parts += [tag("h3", trial["baselineTitle"]), tag("p", trial["baseline"]), link(thesis["repoUrl"], thesis["repoUrl"])]

    parts += [tag("h2", icai["headline"]), tag("p", icai["note"])]
    for p in icai["projects"]:
        parts += [tag("h3", p["title"]), tag("p", p["course"]), tag("p", p["summary"]), many(f"{f['title']}: {f['detail']}" for f in p["facts"]), tag("p", ", ".join(p["tools"]))]

    parts += [tag("h2", desk["headline"]), tag("p", desk["summary"]), many(f"{l['title']}: {l['detail']}" for l in desk["learned"]), many(step["text"] for step in desk["demo"]["steps"]), link(desk["repoUrl"], desk["repoUrl"])]

    parts += [tag("h2", tutoring["headline"]), many(s["name"] + (f": {s['detail']}" if s.get("detail") else "") for s in tutoring["subjects"]),
              many(f"{f['title']}: {f['detail']}" for f in tutoring["facts"])]

    parts += [tag("h2", after["headline"]), many(f"{g['title']}, {g['value'][0].lower() + g['value'][1:]}: {g['detail']}" for g in after["goals"]), tag("h2", after["contactTitle"])]
    parts += [link(c["value"], c["url"]) for c in after["contact"] if c.get("url")]
    return "\n".join(parts)


page = open(page_file, encoding="utf-8").read()
for marker, words in (("<!-- words: head -->", head()), ("<!-- words: story -->", plain())):
    if page.count(marker) != 1:
        sys.exit(f"{page_file} should have {marker} once.")
    page = page.replace(marker, words)
open(page_file, "w", encoding="utf-8").write(page)
