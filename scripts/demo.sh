#!/usr/bin/env bash
# Helpers for the README demo material (needs a booted iOS simulator).
#   scripts/demo.sh prepare        clean status bar (9:41, full battery)
#   scripts/demo.sh shot [name]    screenshot  -> docs/screenshots/<name>.png
#   scripts/demo.sh record         screen recording -> docs/demo.mp4 (Ctrl+C to stop)
#   scripts/demo.sh dark | light   switch the simulator appearance
set -euo pipefail

OUT="$(cd "$(dirname "$0")/.." && pwd)/docs"
mkdir -p "$OUT/screenshots"

case "${1:-}" in
  prepare)
    xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100 \
      --cellularMode active --cellularBars 4 --wifiBars 3
    echo "Status bar cleaned. Undo with: xcrun simctl status_bar booted clear" ;;
  shot)
    NAME="${2:-$(date +%H%M%S)}"
    xcrun simctl io booted screenshot "$OUT/screenshots/$NAME.png"
    echo "Saved docs/screenshots/$NAME.png" ;;
  record)
    echo "Recording to docs/demo.mp4 — press Ctrl+C to stop."
    xcrun simctl io booted recordVideo --codec=h264 --force "$OUT/demo.mp4" ;;
  dark)  xcrun simctl ui booted appearance dark ;;
  light) xcrun simctl ui booted appearance light ;;
  *) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
