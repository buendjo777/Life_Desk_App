#!/bin/bash
# Builds AboutJose in release, assembles AboutJose.app with the story and the website's page it shows,
# signs it ad hoc and installs it to ~/Applications. The sibling of build-app.sh, at the same zero cost.
set -euo pipefail
cd "$(dirname "$0")/.."
# The repo is in iCloud Drive, which moves old build files off the Mac; a build would then wait for each of them.
export SWIFTPM_BUILD_DIR="${SWIFTPM_BUILD_DIR:-$HOME/Library/Caches/AboutJose}"

# The app shows the website's page version. If the words changed since docs/ was built, build that first.
if ! sed -e '1s/^window\.STORY = //' -e '/^;$/,$d' docs/page/data.js | cmp -s - about/story.json; then
  scripts/build-web.sh
fi

swift build -c release --product AboutJose
BIN="$(swift build -c release --show-bin-path)/AboutJose"

# Assemble outside the repo: codesign refuses a bundle that carries Finder attributes (see build-app.sh).
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/AboutJose.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/AboutJose"
cp scripts/AboutJose-Info.plist "$APP/Contents/Info.plist"
cp about/story.json "$APP/Contents/Resources/story.json"
# The website's own page, pictures and shader (with its licence).
cp -R docs/page "$APP/Contents/Resources/site"

# The icon is drawn by the app itself, then packed with iconutil.
ICONSET="$STAGE/AppIcon.iconset"
if "$BIN" --render-icon "$ICONSET" >/dev/null 2>&1; then
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
fi

find "$APP" -name .DS_Store -delete
xattr -cr "$APP"
codesign --force --deep --sign - --requirements '=designated => identifier "app.aboutjose.mac"' "$APP"

mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/AboutJose.app"
ditto --norsrc --noextattr "$APP" "$HOME/Applications/AboutJose.app"
codesign --verify --deep --strict "$HOME/Applications/AboutJose.app"
echo "Installed $HOME/Applications/AboutJose.app"
