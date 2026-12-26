#!/bin/bash
# Builds the press kit that press.html offers: phosphor-press-kit.zip, phosphor-fact-sheet.pdf, previews/ and logo/.
#
#   website/assets/press/build.sh
#
# What goes in, and where it comes from:
#   README.txt          here
#   words and facts     the words from ../../press.html, the fact sheet from fact-sheet.html
#   logo/, icon/        ../brand
#   fonts/              here, only for the fact sheet: see the note in it
#   screenshots/        here. They are captures of the app from Tools/appstore-screenshots/capture.sh
#   pictures/           drawn again from ../social.html at three times the size, big enough to print
#
# Needs macOS (Impact, for the made-up ads), Google Chrome, and cwebp and rsvg-convert:
#   brew install webp librsvg
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SITE="$DIR/../.."
BRAND="$DIR/../brand"
CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
KIT="$WORK/phosphor-press-kit"
mkdir -p "$KIT"/{logo/svg,logo/png,icon,screenshots/iphone,screenshots/ipad,pictures} "$DIR"/{previews,logo}

chrome() {
  # The user agent ends up in the PDF as its author's software. It names this Mac, so it is replaced.
  "$CHROME" --headless --disable-gpu --hide-scrollbars --user-data-dir="$WORK/profile" --user-agent=Phosphor \
    --allow-file-access-from-files --virtual-time-budget=10000 --run-all-compositor-stages-before-draw "$@" >/dev/null 2>&1 </dev/null
}

# ---- Pictures: id in social.html, name in the kit, scale -------------------------------------------
while read -r id name; do
  read -r file w h < <(perl -ne 'print "$1 $2 $3\n" if /id="'"$id"'" data-file="([^"]+)" style="width:(\d+)px;height:(\d+)px/' "$DIR/../social.html")
  chrome --force-device-scale-factor=3 --window-size="$w,$h" --screenshot="$KIT/pictures/phosphor-$name.png" "file://$DIR/../social.html?only=$id"
  cwebp -quiet -resize 0 620 -q 86 -m 6 -sharp_yuv "$DIR/../generated/$file" -o "$DIR/previews/$name.webp"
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
for file in "$DIR"/screenshots/phosphor-*.png; do
  name="$(basename "$file" .png)"; name="${name#phosphor-}"
  case $name in iphone-*) width=640;; *) width=1240;; esac
  cp "$file" "$KIT/screenshots/${name%%-*}/"
  cwebp -quiet -resize "$width" 0 -q 86 -m 6 -sharp_yuv "$file" -o "$DIR/previews/$name.webp"
done

# ---- Logo and icon: the names say where each one goes -----------------------------------------------
while read -r file name; do
  cp "$BRAND/$file.svg" "$KIT/logo/svg/$name.svg"
  # The one-colour logos take the colour of the text around them. Drawing programs have no such text, and some then draw
  # nothing, so these copies have the colour written into them. press.html links to them too.
  if grep -q currentColor "$BRAND/$file.svg"; then
    perl -pe 's/ color="#2E1126"//; s/currentColor/#2E1126/g' "$BRAND/$file.svg" > "$KIT/logo/svg/$name.svg"
    cp "$KIT/logo/svg/$name.svg" "$DIR/logo/"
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
cp "$DIR/README.txt" "$KIT/README.txt"
python3 - "$SITE/press.html" "$KIT/phosphor-words.txt" <<'PY'
import html, re, sys, textwrap
page = open(sys.argv[1], encoding="utf-8").read()
def words(id):
    block = re.search(r'<div id="%s">(.*?)</div>' % id, page, re.S)[1]
    return [html.unescape(re.sub(r"<[^>]+>", "", p)) for p in re.findall(r"<p>(.*?)</p>", block, re.S)]
out = []
for id, title, count in (("w1", "ONE SENTENCE", None), ("w50", "50 WORDS", 50), ("w150", "150 WORDS", 150)):
    text = words(id)
    have = sum(len(p.split()) for p in text)
    if count and have != count: sys.exit("press.html says %d words, but there are %d." % (count, have))
    out += [title, ""] + ["\n\n".join(text)] + ["", ""]
# Straight quotes, so that the file is plain ASCII and reads the same in every editor.
open(sys.argv[2], "w", encoding="ascii").write("\n".join(out).rstrip().replace("’", "'") + "\n")
PY
chrome --no-pdf-header-footer --print-to-pdf="$DIR/phosphor-fact-sheet.pdf" "file://$DIR/fact-sheet.html"
cp "$DIR/phosphor-fact-sheet.pdf" "$KIT/"

# ---- The zip ----------------------------------------------------------------------------------------
# -X leaves out the owner of the files, and they all get the same date: the day the kit was built.
find "$KIT" -name .DS_Store -delete
find "$KIT" -exec touch -t "$(date +%Y%m%d1200)" {} +
rm -f "$DIR/phosphor-press-kit.zip"
(cd "$WORK" && find phosphor-press-kit -type f | LC_ALL=C sort | zip -X -q -9 "$DIR/phosphor-press-kit.zip" -@)

bytes="$(stat -f %z "$DIR/phosphor-press-kit.zip")"
[ "$bytes" -lt 25000000 ] || { echo "The kit is over 25 MB." >&2; exit 1; }
size="$(( (bytes + 500000) / 1000000 )) MB"
perl -pi -e 's|(<span id="kit-size">)[^<]*|${1}'"$size"'|' "$SITE/press.html"
unzip -l "$DIR/phosphor-press-kit.zip"
echo "phosphor-press-kit.zip: $size, now also on press.html"
