#!/bin/bash
# Builds the web copy of AboutJose into docs/: one static page, no server, nothing to install to read it.
# The words come from about/story.json and the colours from the app itself, so the page cannot drift from either.
# docs/ is what GitHub Pages serves (Settings → Pages → main, /docs). Open docs/index.html to read it locally.
set -euo pipefail
cd "$(dirname "$0")/.."
# The repo is in iCloud Drive, which moves old build files off the Mac; a build would then wait for each of them.
export SWIFTPM_BUILD_DIR="${SWIFTPM_BUILD_DIR:-$HOME/Library/Caches/AboutJose}"

swift build --product AboutJose
BIN="$(swift build --show-bin-path)/AboutJose"

OUT="docs"
rm -rf "$OUT"
mkdir -p "$OUT/screens"
# The real figures from the thesis.
cp -R about/thesis "$OUT/thesis"
cp web/index.html "$OUT/index.html"
# The title, the link preview and the story as plain text go into the page itself. SITE is where GitHub Pages serves it.
SITE="https://buendjo777.github.io/Life_Desk_App/"
python3 scripts/web-words.py about/story.json "$OUT/index.html" "$SITE"
# The launch sequence, the shader it uses (with its licence), and its picture inlined so it also works opened from disk.
cp web/intro.html "$OUT/intro.html"
cp -R web/vendor "$OUT/vendor"
NORMAL="$(sed -n '/"images"/,/\]/s/^ *"\([^"]*\)",*$/\1/p' about/story.json | head -1)"
printf 'window.INTRO_IMAGE = "data:image/jpeg;base64,%s";\n' "$(base64 < "about/thesis/$NORMAL.jpg" | tr -d '\n')" > "$OUT/intro-image.js"
# The tab shows the app's own icon.
DRAWN="$(mktemp -d)"
trap 'rm -rf "$DRAWN"' EXIT
"$BIN" --render-icon "$DRAWN/app.iconset" >/dev/null 2>&1
cp "$DRAWN/app.iconset/icon_32x32@2x.png" "$OUT/icon.png"
# The picture a shared link shows.
"$BIN" --render-card "$DRAWN/share.png"
sips -s format jpeg -s formatOptions 82 "$DRAWN/share.png" --out "$OUT/share.jpg" >/dev/null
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
