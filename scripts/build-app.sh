#!/bin/bash
# Builds Nabiz.app (universal: Apple Silicon + Intel) into ./dist.
# Usage: scripts/build-app.sh [signing identity]   (default "-" = ad-hoc)
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${1:--}"
APP="dist/Nabiz.app"

swift build -c release --arch arm64 --arch x86_64 --product Nabiz
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Nabiz"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Nabiz"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"

# Hardened runtime + sandbox entitlements. --timestamp only for real identities.
TS_FLAG=()
[ "$IDENTITY" != "-" ] && TS_FLAG=(--timestamp)
codesign --force --options runtime ${TS_FLAG[@]+"${TS_FLAG[@]}"} \
  --entitlements Resources/Nabiz.entitlements --sign "$IDENTITY" "$APP"

codesign --verify --strict --verbose=2 "$APP"
echo "Built $APP"
