#!/bin/zsh
# App Store screenshots on a 6.9" and a 6.3" simulator, per language, day and night, named <locale>-<size>-<look>-<shot>.png.
# A second pass at accessibility text size AX4 goes to <output-dir>/accessibility: for checking layouts, not for upload.
#   scripts/screenshots.sh [output-dir]
# Environment: PRO_MAX, PRO (simulator UDIDs; default: the first available iPhone 17 Pro Max and iPhone 17 Pro),
#   WAIT (seconds to let each launch settle; default 10, raise it on a busy machine).
#   MENULET_DERIVED (reuse this task's verified build directory).
set -euo pipefail
ROOT="${0:A:h:h}"
OUT="${1:-$ROOT/.build/screenshots}"
mkdir -p "$OUT/accessibility"
cd "$ROOT"
xcodegen generate --spec project.yml --quiet
DERIVED="${MENULET_DERIVED:-$ROOT/.build/xcode}"
xcodebuild -project Xiaojiudan.xcodeproj -scheme Xiaojiudan -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$DERIVED" -jobs 2 build CODE_SIGNING_ALLOWED=NO ARCHS=arm64 -quiet > "$OUT/build.log" 2>&1 || {
  tail -60 "$OUT/build.log"
  exit 1
}
APP="$DERIVED/Build/Products/Debug-iphonesimulator/Xiaojiudan.app"
BUNDLE=com.ziweiliu.xiaojiudan
# App Store locale, in-app language, system region. Amounts follow the region (ounces for en_US), as on a fresh install.
LANGUAGES=(en-US en en_US zh-Hans zh-Hans zh_CN)

prepare() { # udid
  xcrun simctl boot "$1" 2>/dev/null || true
  xcrun simctl bootstatus "$1" -b >/dev/null
  xcrun simctl status_bar "$1" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4
  xcrun simctl install "$1" "$APP"
}

shoot() { # udid size appearance locale language region output-dir [launch arguments for every shot...]
  local udid=$1 size=$2 look=$3 locale=$4 language=$5 region=$6 dir=$7
  shift 7
  local extra=("$@")
  xcrun simctl ui "$udid" appearance "$look"
  launch() {
    xcrun simctl terminate "$udid" $BUNDLE 2>/dev/null || true
    xcrun simctl launch "$udid" $BUNDLE -ui-testing -app-language "$language" -AppleLanguages "($language)" -AppleLocale "$region" -volume-unit auto "${extra[@]}" "$@" >/dev/null
    sleep "${WAIT:-10}"
  }
  snap() { xcrun simctl io "$udid" screenshot "$dir/$locale-$size-$look-$1.png" >/dev/null 2>&1; print "$dir/$locale-$size-$look-$1.png"; }
  seeded() { launch -seed-cabinet -seed-journal -seed-shopping "$@"; }
  launch; snap 0-welcome
  seeded; snap 1-menu
  seeded -route xiaojiudan://recipe/negroni; sleep 1; snap 2-recipe
  seeded -route xiaojiudan://tab/cabinet; snap 3-cabinet
  seeded -route xiaojiudan://tab/tonight; snap 4-tonight
  seeded -route xiaojiudan://tab/journal; snap 5-journal
  seeded -route 'xiaojiudan://follow/mojito?step=2'; snap 6-follow
}

PRO_MAX="${PRO_MAX:-$(xcrun simctl list devices available | grep -m1 "iPhone 17 Pro Max (" | grep -oE "[0-9A-F-]{36}")}"
PRO="${PRO:-$(xcrun simctl list devices available | grep -m1 "iPhone 17 Pro (" | grep -oE "[0-9A-F-]{36}")}"
for udid size in "$PRO_MAX" 6.9 "$PRO" 6.3; do
  prepare "$udid"
  for look in light dark; do
    for locale language region in $LANGUAGES; do shoot "$udid" "$size" "$look" "$locale" "$language" "$region" "$OUT"; done
  done
done

# The smaller phone at AX4 text size, set per launch so the simulator's own setting is never touched.
for locale language region in $LANGUAGES; do
  shoot "$PRO" 6.3 light "$locale" "$language" "$region" "$OUT/accessibility" -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXL
done
