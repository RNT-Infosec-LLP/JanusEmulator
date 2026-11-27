#!/usr/bin/env bash
# Builds a Release "Janus Emulator.app" and packages it into a drag-to-install DMG.
#   ./scripts/make-dmg.sh            -> dist/JanusEmulator-<version>-arm64.dmg
# Requires Xcode (uses it even if xcode-select points at the Command Line Tools).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! xcodebuild -version >/dev/null 2>&1; then
  export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
fi

DERIVED="$ROOT/build/DerivedData"
APP="$DERIVED/Build/Products/Release/Janus Emulator.app"
DIST="$ROOT/dist"

echo "==> Building Release app"
xcodebuild -project JanusEmulator.xcodeproj -scheme JanusEmulator -configuration Release \
  -derivedDataPath "$DERIVED" -destination 'platform=macOS,arch=arm64' build -quiet

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="$DIST/JanusEmulator-$VERSION-arm64.dmg"

echo "==> Verifying signature"
codesign --verify --deep --strict "$APP"

echo "==> Packaging $DMG"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Janus Emulator.app"
ln -s /Applications "$STAGE/Applications"
mkdir -p "$DIST"
rm -f "$DMG"
hdiutil create -volname "Janus Emulator $VERSION" -srcfolder "$STAGE" \
  -fs HFS+ -format UDZO -imagekey zlib-level=9 "$DMG" >/dev/null

( cd "$DIST" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256" )
echo "==> Done: $DMG"
cat "$DMG.sha256"
