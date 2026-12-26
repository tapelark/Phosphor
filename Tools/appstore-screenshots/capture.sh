#!/bin/bash
# Builds the app and captures its screens into raw/ (git-ignored): the ones render.sh uses, and a few
# more that are good to send to the press as they are.
#
#   capture.sh                 everything
#   capture.sh <name> ...      only these, named as in SHOTS below
#
#   HOST=studio                build and capture on that Mac over SSH; needs Xcode 27 and XcodeGen there
#   SRC=<folder>               take the app from another copy of this repository
#   OUT=<folder>               put the captures somewhere else than raw/
#   KEEP=1                     leave the two simulators for the next run, which then starts faster
#
# The screens hold made-up data from the debug-only screenshot mode (Phosphor/ScreenshotMode.swift):
# the Simulator has no filter and no App Store. Release builds do not contain it.
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="${SRC:-$DIR/../..}"
OUT="${OUT:-$DIR/raw}"
HOST="${HOST:-}"
WORK=/tmp/phosphor-screenshots

# name | device | appearance | screen | state
# iphone is held upright; ipad-wide is the iPad on its side.
# The two plans are for App Review: App Store Connect wants a picture with each subscription.
SHOTS='
iphone-home|iphone|light|home|
iphone-paused|iphone|light|home|paused
iphone-blocking|iphone|light|blocking|
iphone-check|iphone|light|check|
iphone-allowed|iphone|light|check|just-allowed
iphone-trackers|iphone|light|category|trackers
iphone-adult|iphone|light|category|adult
iphone-plans-yearly|iphone|light|paywall|yearly
iphone-plans-monthly|iphone|light|paywall|monthly
iphone-dark-home|iphone|dark|home|
iphone-dark-check|iphone|dark|check|
iphone-dark-blocking|iphone|dark|blocking|empty
ipad-home|ipad|light|home|
ipad-dark-home|ipad|dark|home|
ipad-wide-home|ipad-wide|light|home|
ipad-wide-paused|ipad-wide|light|home|paused
ipad-wide-check|ipad-wide|light|check|
ipad-wide-trackers|ipad-wide|light|category|trackers
ipad-wide-adult|ipad-wide|light|category|adult
ipad-wide-dark-home|ipad-wide|dark|home|
ipad-wide-dark-some-off|ipad-wide|dark|blocking|some-off
'

if [ $# -gt 0 ]; then
  WANTED=""
  for name in "$@"; do
    line="$(grep "^$name|" <<<"$SHOTS")" || { echo "No such capture: $name" >&2; exit 1; }
    WANTED="$WANTED$line"$'\n'
  done
  SHOTS="$WANTED"
fi

there() { if [ -n "$HOST" ]; then ssh -o BatchMode=yes "$HOST" "$@"; else bash -c "$*"; fi; }

there "mkdir -p $WORK/src"
rsync -a --delete --exclude .git --exclude .claude --exclude .build --exclude build --exclude Phosphor.xcodeproj \
  --exclude Config/Secrets.xcconfig --exclude PIRServer --exclude Tools --exclude screenshots --exclude website \
  "$SRC/" "${HOST:+$HOST:}$WORK/src/"

{ printf 'WORK=%q KEEP=%q SHOTS=%q\n' "$WORK" "${KEEP:-}" "$SHOTS"; cat <<'REMOTE'; } | there "bash -s"
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}" PATH="$PATH:/opt/homebrew/bin"
BUNDLE=com.nestclaw.phosphor
rm -rf "$WORK/raw"; mkdir -p "$WORK/raw"

echo "Building"
cd "$WORK/src"
xcodegen generate --quiet
xcodebuild -project Phosphor.xcodeproj -scheme Phosphor -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$WORK/dd" \
  CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES ARCHS=arm64 build >"$WORK/build.log" 2>&1 ||
  { grep -E 'error:' "$WORK/build.log" | sort -u; exit 1; }
APP="$WORK/dd/Build/Products/Debug-iphonesimulator/Phosphor.app"

# simctl cannot turn a device, and an iPad app that shares the screen cannot turn itself.
# A copy of the app that knows only one orientation comes up that way.
turned() { # folder, orientation
  rm -rf "$WORK/$1"; mkdir "$WORK/$1"; cp -R "$APP" "$WORK/$1/"
  plutil -replace UISupportedInterfaceOrientations -json "[\"UIInterfaceOrientation$2\"]" "$WORK/$1/Phosphor.app/Info.plist"
  plutil -replace UIRequiresFullScreen -bool YES "$WORK/$1/Phosphor.app/Info.plist"
}
turned upright Portrait
turned wide LandscapeRight

# Simulators of our own, so that nobody else's settings change, and in US English for "9:41".
MADE=""
cleanup() {
  [ -n "$KEEP" ] && return
  for id in $MADE; do xcrun simctl shutdown "$id" 2>/dev/null || true; xcrun simctl delete "$id" || true; done
}
trap cleanup EXIT

simulator() { # name, device type: sets ID
  ID="$(xcrun simctl list devices available | sed -nE "s/^ *$1 \(([0-9A-F-]{36})\).*/\1/p" | head -1)"
  if [ -z "$ID" ]; then
    ID="$(xcrun simctl create "$1" "$2" 2>/dev/null)"
    xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" -b >/dev/null
    xcrun simctl spawn "$ID" defaults write -g AppleLocale en_US
    xcrun simctl spawn "$ID" defaults write -g AppleLanguages -array en-US
    # Full Screen Apps: no window handle in the corner of the iPad.
    xcrun simctl spawn "$ID" defaults write com.apple.springboard SBChamoisWindowingEnabled -bool false
    xcrun simctl spawn "$ID" defaults write com.apple.springboard SBMedusaMultitaskingEnabled -bool false
    xcrun simctl shutdown "$ID"
  fi
  [[ "$MADE" == *"$ID"* ]] || MADE="$MADE $ID"
  xcrun simctl bootstatus "$ID" -b >/dev/null
  xcrun simctl status_bar "$ID" override --time 9:41 --batteryState discharging --batteryLevel 100 \
    --wifiBars 3 --cellularBars 4 >/dev/null
}

for device in iphone ipad ipad-wide; do
  grep -q "|$device|" <<<"$SHOTS" || continue
  case $device in
    iphone)    simulator "Phosphor screenshots iPhone" "iPhone 18 Pro"; app="$APP"; size=1206x2622;;
    ipad)      simulator "Phosphor screenshots iPad" "iPad Pro 13-inch (M5)"; app="$WORK/upright/Phosphor.app"; size=2064x2752;;
    ipad-wide) simulator "Phosphor screenshots iPad" "iPad Pro 13-inch (M5)"; app="$WORK/wide/Phosphor.app"; size=2752x2064;;
  esac
  xcrun simctl uninstall "$ID" $BUNDLE 2>/dev/null || true
  xcrun simctl install "$ID" "$app"
  wait=12 # The first launch imports the built-in lists.
  while IFS='|' read -r name on appearance screen state; do
    [ "$on" = "$device" ] || continue
    xcrun simctl ui "$ID" appearance "$appearance"
    # A simulator that has just started can refuse the first launch.
    for try in 1 2 3 4 5; do
      SIMCTL_CHILD_PHOSPHOR_ASSUME_SUBSCRIBED=1 SIMCTL_CHILD_PHOSPHOR_SCREENSHOT="$screen" SIMCTL_CHILD_PHOSPHOR_STATE="$state" \
        xcrun simctl launch --terminate-running-process "$ID" $BUNDLE -AppleLanguages '(en)' -AppleLocale en_US >/dev/null 2>&1 </dev/null && break
      [ $try -lt 5 ] || { echo "$name: the app did not start" >&2; exit 1; }
      sleep 5
    done
    sleep $wait; wait=4
    xcrun simctl io "$ID" screenshot "$WORK/raw/$name.png" >/dev/null 2>&1 </dev/null
    got="$(sips -g pixelWidth -g pixelHeight "$WORK/raw/$name.png" | awk '/pixel/ {print $2}' | paste -sd x -)"
    [ "$got" = "$size" ] || { echo "$name is $got, not $size" >&2; exit 1; }
    echo "$name"
  done <<<"$SHOTS"
done
REMOTE

mkdir -p "$OUT"
rsync -a "${HOST:+$HOST:}$WORK/raw/" "$OUT/"
