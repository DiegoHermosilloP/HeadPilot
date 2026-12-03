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

# Signing: a stable certificate lets macOS keep the Accessibility permission across rebuilds.
# Uses $SIGN_IDENTITY if set, else the first "Apple Development" certificate, else ad-hoc.
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | awk '/Apple Development/ {print $2; exit}')"
fi
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --sign "$SIGN_IDENTITY" "$APP"
  echo "Signed with certificate $SIGN_IDENTITY"
else
  codesign --force --sign - "$APP"
  echo "Ad-hoc signed (macOS may ask for Accessibility again after each rebuild)"
fi
echo "Built $APP"

if [[ "${1:-}" == "--open" ]]; then
  pkill -x HeadPilot 2>/dev/null && sleep 1 || true
  open "$APP"
fi
