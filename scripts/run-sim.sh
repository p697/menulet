#!/bin/zsh
# Build, install and launch 小酒单 on a simulator, then save a screenshot.
#   scripts/run-sim.sh [screenshot.png] [launch args...]
# Environment: SIM_UDID (default: first booted device), DERIVED (default: .build/xcode)
set -euo pipefail
ROOT="${0:A:h:h}"
cd "$ROOT"
OUT="${1:-$ROOT/.build/screenshot.png}"
shift || true
UDID="${SIM_UDID:-$(xcrun simctl list devices booted -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; print(next(x["udid"] for v in d.values() for x in v))')}"
DERIVED="${DERIVED:-$ROOT/.build/xcode}"
xcodegen generate --spec project.yml --quiet
xcodebuild -project Xiaojiudan.xcodeproj -scheme Xiaojiudan -destination "id=$UDID" -derivedDataPath "$DERIVED" \
  build CODE_SIGNING_ALLOWED=NO -quiet
xcrun simctl terminate "$UDID" com.ziweiliu.xiaojiudan 2>/dev/null || true
xcrun simctl install "$UDID" "$DERIVED/Build/Products/Debug-iphonesimulator/Xiaojiudan.app"
xcrun simctl launch "$UDID" com.ziweiliu.xiaojiudan "$@" >/dev/null
sleep "${WAIT:-3}"
xcrun simctl io "$UDID" screenshot "$OUT" >/dev/null 2>&1
print "$OUT"
