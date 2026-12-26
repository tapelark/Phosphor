#!/bin/bash
# Builds what the press page offers to download: static/assets/press/phosphor-press-kit.zip and phosphor-fact-sheet.pdf.
# It also draws the small pictures of that page (media/press/previews) and the logos in one colour (media/press/logo).
#
#   website/sources/press/build.sh
#
# What goes in, and where it comes from:
#   words and facts     the content of the site, so they are written once: content/press-words, content/press-facts,
#                       content/press/press.md and content/facts/phosphor.md. texts.mjs puts them in README.txt,
#                       phosphor-words.txt and fact-sheet.html
#   logo/, icon/        media/brand
#   fonts/              here, only for the fact sheet: see the note in it
#   screenshots/        media/press/screenshots. They are captures of the app from Tools/appstore-screenshots/capture.sh
#   pictures/           drawn again from ../social/social.html at three times the size, big enough to print
#
# Needs macOS (Impact, for the made-up ads), Google Chrome, Node.js after "npm ci" in website/, and cwebp and rsvg-convert:
#   brew install webp librsvg
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SITE="$(cd "$DIR/../.." && pwd)"
SOCIAL="$SITE/sources/social/social.html"
PRESS="$SITE/media/press"
BRAND="$SITE/media/brand"
OUT="$SITE/static/assets/press"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
KIT="$WORK/phosphor-press-kit"
mkdir -p "$KIT"/{logo/svg,logo/png,icon,screenshots/iphone,screenshots/ipad,pictures} "$PRESS"/{previews,logo}

chrome() {
  # The user agent ends up in the PDF as its author's software. It names this Mac, so it is replaced.
  "$CHROME" --headless --disable-gpu --hide-scrollbars --user-data-dir="$WORK/profile" --user-agent=Phosphor \
    --allow-file-access-from-files --virtual-time-budget=10000 --run-all-compositor-stages-before-draw "$@" >/dev/null 2>&1 </dev/null
}

# ---- Pictures: id in social.html, name in the kit, scale -------------------------------------------
while read -r id name; do
  read -r file w h < <(perl -ne 'print "$1 $2 $3\n" if /id="'"$id"'" data-file="([^"]+)" style="width:(\d+)px;height:(\d+)px/' "$SOCIAL")
  chrome --force-device-scale-factor=3 --window-size="$w,$h" --screenshot="$KIT/pictures/phosphor-$name.png" "file://$SOCIAL?only=$id"
  cwebp -quiet -resize 0 620 -q 86 -m 6 -sharp_yuv "$SITE/media/social/$file" -o "$PRESS/previews/$name.webp"
done <<'END'
og light-on-ads-off
ig-post no
x-post-how we-know-where-ads-live
ig-portrait this-used-to-be-an-ad
x-post-privacy keeps-watch
ig-story five-more-minutes
ph-gallery-2 four-rings
x-post-nothing nothing-to-see-here
END

# ---- Screenshots ------------------------------------------------------------------------------------
for file in "$PRESS"/screenshots/phosphor-*.png; do
  name="$(basename "$file" .png)"; name="${name#phosphor-}"
  case $name in iphone-*) width=640;; *) width=1240;; esac
  cp "$file" "$KIT/screenshots/${name%%-*}/"
  cwebp -quiet -resize "$width" 0 -q 86 -m 6 -sharp_yuv "$file" -o "$PRESS/previews/$name.webp"
done

# ---- Logo and icon: the names say where each one goes -----------------------------------------------
while read -r file name; do
  cp "$BRAND/$file.svg" "$KIT/logo/svg/$name.svg"
  # The one-colour logos take the colour of the text around them. Drawing programs have no such text, and some then draw
  # nothing, so these copies have the colour written into them. The press page links to them too.
  if grep -q currentColor "$BRAND/$file.svg"; then
    perl -pe 's/ color="#2E1126"//; s/currentColor/#2E1126/g' "$BRAND/$file.svg" > "$KIT/logo/svg/$name.svg"
    cp "$KIT/logo/svg/$name.svg" "$PRESS/logo/"
  fi
  if [ -f "$BRAND/$file-2048.png" ]; then cp "$BRAND/$file-2048.png" "$KIT/logo/png/$name.png"
  else rsvg-convert -w 1024 "$BRAND/$file.svg" -o "$KIT/logo/png/$name.png"; fi
done <<'END'
logo phosphor-mark
logo-dark phosphor-mark-on-dark
logo-mono phosphor-mark-one-colour
logo-wordmark phosphor-name
logo-wordmark-dark phosphor-name-on-dark
logo-wordmark-raspberry phosphor-name-on-raspberry
logo-wordmark-mono phosphor-name-one-colour
logo-wordmark-small phosphor-name-small
logo-wordmark-small-mono phosphor-name-small-one-colour
END

# The corner is the one iOS cuts: SwiftUI's RoundedRectangle(cornerRadius: 1024 * 0.2237, style: .continuous).
CORNER='M1024 512V673.8C1024 774.7 1024 825.1 1006.8 879.3C985.3 938.6 938.6 985.3 879.3 1006.8C825.1 1024 774.7 1024 673.8 1024H350.2C249.3 1024 198.9 1024 144.7 1006.8C85.4 985.3 38.7 938.6 17.2 879.3C0 825.1 0 774.7 0 673.8V350.2C0 249.3 0 198.9 17.2 144.7C38.7 85.4 85.4 38.7 144.7 17.2C198.9 0 249.3 0 350.2 0H673.8C774.7 0 825.1 0 879.3 17.2C938.6 38.7 985.3 85.4 1006.8 144.7C1024 198.9 1024 249.3 1024 350.2Z'
while read -r file name; do
  cp "$BRAND/$file.svg" "$KIT/icon/$name.svg"
  rsvg-convert -w 1024 "$BRAND/$file.svg" -o "$KIT/icon/$name-1024.png"
  perl -pe 's|(</title>)|$1<clipPath id="corner"><path d="'"$CORNER"'"/></clipPath><g clip-path="url(#corner)">|; s|</svg>|</g></svg>|' "$BRAND/$file.svg" > "$KIT/icon/$name-rounded.svg"
  rsvg-convert -w 1024 "$KIT/icon/$name-rounded.svg" -o "$KIT/icon/$name-rounded-1024.png"
done <<'END'
icon phosphor-app-icon
icon-dark phosphor-app-icon-dark
END

# ---- Words and facts --------------------------------------------------------------------------------
# This also counts the 50 and the 150 words again, and stops if they are not 50 and 150.
node "$DIR/texts.mjs" "$KIT" "$WORK"
chrome --no-pdf-header-footer --print-to-pdf="$OUT/phosphor-fact-sheet.pdf" "file://$WORK/fact-sheet.html"
cp "$OUT/phosphor-fact-sheet.pdf" "$KIT/"

# ---- The zip ----------------------------------------------------------------------------------------
# -X leaves out the owner of the files, and they all get the same date: the day the kit was built.
find "$KIT" -name .DS_Store -delete
find "$KIT" -exec touch -t "$(date +%Y%m%d1200)" {} +
rm -f "$OUT/phosphor-press-kit.zip"
(cd "$WORK" && find phosphor-press-kit -type f | LC_ALL=C sort | zip -X -q -9 "$OUT/phosphor-press-kit.zip" -@)

bytes="$(stat -f %z "$OUT/phosphor-press-kit.zip")"
[ "$bytes" -lt 25000000 ] || { echo "The kit is over 25 MB, more than Cloudflare Pages takes." >&2; exit 1; }
# The site compares its texts with these, and says so when the kit has become old.
cp "$WORK/kit-texts.json" "$DIR/kit-texts.json"
unzip -l "$OUT/phosphor-press-kit.zip"
echo "phosphor-press-kit.zip: $(( (bytes + 500000) / 1000000 )) MB. The press page shows the size by itself."
