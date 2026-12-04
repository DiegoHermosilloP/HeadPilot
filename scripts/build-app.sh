#!/bin/bash
# Builds HeadPilot.app into ./build.
# Usage: scripts/build-app.sh [--debug] [--open]
#   --debug  debug build, which includes developer tools such as the design snapshots
#   --open   quit any running copy and launch the new one
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release
OPEN=0
for arg in "$@"; do
  case "$arg" in
    --debug) CONFIG=debug ;;
    --open) OPEN=1 ;;
    *) echo "Unknown option: $arg"; exit 1 ;;
  esac
done

swift build -c "$CONFIG"
BIN="$(swift build -c "$CONFIG" --show-bin-path)/HeadPilot"

APP="build/HeadPilot.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/HeadPilot"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/Localization/*.lproj "$APP/Contents/Resources/"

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

if [[ "$OPEN" == 1 ]]; then
  pkill -x HeadPilot 2>/dev/null && sleep 1 || true
  open "$APP"
fi
