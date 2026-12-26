#!/bin/bash
# Draws the App Store screenshots from template.html and the captures in raw/ (see capture.sh).
#
#   render.sh                  all of them, in every size, and the pictures in the README
#   render.sh <name> ...       only these, for example iphone-1-on
#
# They go to out/<device>-<size>/. The order in the names is the order in the App Store.
#   iphone-1206x2622   "iPhone with Dynamic Island (medium display)", the size Apple requires
#   iphone-1242x2688   "iPhone with Face ID (large display)", which Apple also scales for the biggest iPhones
#   ipad-2064x2752     "iPad 13-inch display", the size Apple requires
#   artwork            "Header" and "Search Results" (see artwork.html), shown from iOS 27
# Sizes checked on 2026-12-26 at
# https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
# iPhone Duo pictures are required from April 2027 for apps built with the iOS 27.1 SDK.
#
# Rules for the words: at most six, one joke at most. No prices, no numbers of anything blocked, no
# "all ads", "every app", "best" or "first": App Review reads these too. A site in a picture is a
# made-up one that ends in .example.
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
README="$DIR/../../screenshots/readme"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
PROFILE="$(mktemp -d)"
trap 'rm -rf "$PROFILE"' EXIT

wanted() { [ -z "$ONLY" ] || [[ " $ONLY " == *" $1 "* ]]; }
ONLY="$*"

draw() { # name, width, height, file
  "$CHROME" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --user-data-dir="$PROFILE" \
    --allow-file-access-from-files --default-background-color=00000000 --virtual-time-budget=10000 \
    --window-size="$2,$3" --screenshot="$4" "file://$DIR/template.html?shot=$1&w=$2&h=$3" >/dev/null 2>&1 </dev/null
  echo "$(basename "$(dirname "$4")")/$(basename "$4")"
}

# The header and the search pictures, from artwork.html. "header" serves both kinds of header.
while read -r name size; do
  wanted "$name" || continue
  mkdir -p "$DIR/out/artwork"
  "$CHROME" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --user-data-dir="$PROFILE" \
    --allow-file-access-from-files --virtual-time-budget=10000 --window-size="${size/x/,}" \
    --screenshot="$DIR/out/artwork/$name-$size.png" "file://$DIR/artwork.html?art=$name" >/dev/null 2>&1 </dev/null
  echo "artwork/$name-$size.png"
done <<'END'
header 5244x2950
search 3840x2560
search-trackers 3840x2560
search-adult 3840x2560
END

names="$(perl -ne 'print "$1 $2\n" if /^    "([\w-]+)":\s*\{ image: "([\w-]+)"/' "$DIR/template.html")"

while read -r name image <&3; do
  wanted "$name" || continue
  [ -f "$DIR/raw/$image.png" ] || { echo "raw/$image.png is missing. Run capture.sh first." >&2; exit 1; }
  device="${name%%-*}"
  case $device in
    iphone) sizes="1206x2622 1242x2688";;
    ipad)   sizes="2064x2752";;
    readme) draw "$name" 1280 970 "$README/05-${name#readme-}.png"; continue;;
  esac
  for size in $sizes; do
    mkdir -p "$DIR/out/$device-$size"
    draw "$name" "${size%x*}" "${size#*x}" "$DIR/out/$device-$size/${name#*-}.png"
  done
done 3<<<"$names"

while read -r name file; do
  wanted "$name" || continue
  sips --resampleWidth 600 "$DIR/out/iphone-1206x2622/${name#*-}.png" --out "$README/$file" >/dev/null
  echo "readme/$file"
done <<'END'
iphone-1-on 01-home.png
iphone-3-check 02-check.png
iphone-2-choose 03-lists.png
iphone-5-nap 04-paused.png
END
