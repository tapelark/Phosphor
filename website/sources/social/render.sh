#!/bin/bash
# Draws every picture in social.html (elements with data-file) to website/media/social/*.png,
# copies the link preview to website/static/og.png, and exports the logos in website/media/brand as PNG.
# Uses headless Chrome. Needs macOS for Impact, the font of the made-up ads.
# Usage: website/sources/social/render.sh [id ...]   (no ids: everything)
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$DIR/social.html"
SITE="$(cd "$DIR/../.." && pwd)"
OUT="$SITE/media/social"
BRAND="$SITE/media/brand"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
PROFILE="$(mktemp -d)"
trap 'rm -rf "$PROFILE"' EXIT

mkdir -p "$OUT"

shoot() { # query width height out.png
  "$CHROME" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --user-data-dir="$PROFILE" --default-background-color=00000000 --virtual-time-budget=10000 --run-all-compositor-stages-before-draw \
    --window-size="$2,$3" --screenshot="$4" "file://$SRC?$1" >/dev/null 2>&1 </dev/null
  echo "$(basename "$4") ($2x$3)"
}

perl -ne 'print "$1 $2 $3 $4\n" if /id="([^"]+)" data-file="([^"]+)" style="width:(\d+)px;height:(\d+)px/' "$SRC" |
while read -r id file w h; do
  if [ $# -gt 0 ] && [[ " $* " != *" $id "* ]]; then continue; fi
  shoot "only=$id" "$w" "$h" "$OUT/$file"
done

[ -f "$OUT/og-1200x630.png" ] && cp "$OUT/og-1200x630.png" "$SITE/static/og.png"

[ $# -gt 0 ] && exit 0

# The mark and the wordmark, transparent, for places that do not take SVG.
for name in logo logo-dark logo-mono logo-wordmark logo-wordmark-raspberry logo-wordmark-dark logo-wordmark-mono; do
  read -r vw vh < <(perl -ne 'print "$1 $2\n" if /viewBox="0 0 ([\d.]+) ([\d.]+)"/' "$BRAND/$name.svg")
  for w in 1024 2048; do
    h="$(perl -e 'use POSIX; print ceil($ARGV[0] * $ARGV[2] / $ARGV[1])' "$w" "$vw" "$vh")"
    shoot "logo=$name.svg&w=$w" "$w" "$h" "$BRAND/$name-$w.png"
  done
done
