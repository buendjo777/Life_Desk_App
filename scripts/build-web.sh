#!/bin/bash
# Builds the web copy of AboutJose into docs/: one static page, no server, nothing to install to read it.
# The words come from about/story.json and the colours from the app itself, so the page cannot drift from either.
# docs/ is what GitHub Pages serves (Settings → Pages → main, /docs). Open docs/index.html to read it locally.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build --product AboutJose
BIN="$(swift build --show-bin-path)/AboutJose"

OUT="docs"
rm -rf "$OUT"
mkdir -p "$OUT/screens"
# The real figures from the thesis.
cp -R about/thesis "$OUT/thesis"
cp web/index.html "$OUT/index.html"
# The launch sequence, the shader it uses (with its licence), and its picture inlined so it also works opened from disk.
cp web/intro.html "$OUT/intro.html"
cp -R web/vendor "$OUT/vendor"
NORMAL="$(sed -n '/"images"/,/\]/s/^ *"\([^"]*\)",*$/\1/p' about/story.json | head -1)"
printf 'window.INTRO_IMAGE = "data:image/jpeg;base64,%s";\n' "$(base64 < "about/thesis/$NORMAL.jpg" | tr -d '\n')" > "$OUT/intro-image.js"
# GitHub Pages would otherwise run the folder through Jekyll.
touch "$OUT/.nojekyll"

# The story and the theme as one script, so the page also opens straight from disk.
{
  printf 'window.STORY = '
  cat about/story.json
  printf ';\nwindow.THEME = '
  "$BIN" --web-theme
  printf ';\n'
} > "$OUT/data.js"

# The Desk screens the story names, light and dark: at full size, as the demo zooms into them; about 150 KB each.
for FILE in $(sed -n 's/.*"file": *"\([^"]*\)".*/\1/p' about/story.json); do
  [ -f "design/screenshots/$FILE-dark.png" ] || continue
  for SCHEME in light dark; do
    sips -s format avif -s formatOptions 50 "design/screenshots/$FILE-$SCHEME.png" --out "$OUT/screens/$FILE-$SCHEME.avif" >/dev/null
  done
done

echo "Built $OUT/ ($(du -sh "$OUT" | cut -f1)). Open $OUT/index.html"
