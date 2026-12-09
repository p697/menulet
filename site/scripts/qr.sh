#!/usr/bin/env bash
# Writes level-H SVG QR codes for the TestFlight beta (shown on desktop screens):
#   public/qr-invite.svg     -> beta.invite
#   public/qr-testflight.svg -> beta.testFlight
# Level H survives the center icon overlay. Needs qrencode (brew install qrencode).
set -euo pipefail
cd "$(dirname "$0")/.."
write() { # write <file> <url>
  local svg box path
  svg=$(qrencode -t SVG -l H -m 0 --svg-path --rle -o - "$2")
  box=$(grep -o 'viewBox="[^"]*"' <<<"$svg")
  path=$(grep -o ' d="[^"]*"' <<<"$svg")
  printf '<svg xmlns="http://www.w3.org/2000/svg" %s shape-rendering="crispEdges"><path stroke="#312f28" transform="translate(0,0.5)"%s/></svg>\n' "$box" "$path" > "$1"
  echo "wrote $1 for $2"
}
write public/qr-invite.svg "$(grep -o 'https://testflight.apple.com/join/[A-Za-z0-9]*' src/downloads.mjs)"
write public/qr-testflight.svg "$(grep -o 'https://apps.apple.com/app/testflight/id[0-9]*' src/downloads.mjs)"
