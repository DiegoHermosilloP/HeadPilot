#!/bin/bash
# Builds HeadPilot.app into ./build. Usage: scripts/build-app.sh [--open]
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/HeadPilot"

APP="build/HeadPilot.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/HeadPilot"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Sign with $SIGN_IDENTITY if set (keeps permissions across rebuilds), else ad-hoc.
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--open" ]]; then
  pkill -x HeadPilot 2>/dev/null || true
  open "$APP"
fi
