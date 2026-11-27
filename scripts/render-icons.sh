#!/usr/bin/env bash
# Regenerates the logo SVGs, renders them with headless Chrome, and copies the
# results into the app's asset catalog. Run from anywhere:  ./scripts/render-icons.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOGO="$ROOT/design/logo"
ASSETS="$ROOT/JanusEmulator/Resources/Assets.xcassets"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
[[ -x "$CHROME" ]] || { echo "Google Chrome is required to render the SVGs" >&2; exit 1; }

shot() { # svg-or-html  out.png  WxH
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 \
    --window-size="$3" --screenshot="$2" "file://$1" >/dev/null 2>&1
}

cd "$LOGO"
python3 build-logo.py

# App icon
shot "$LOGO/janus-icon.svg" "$LOGO/preview-icon.png" 1024,1024
mkdir -p "$LOGO/AppIcon.appiconset"
cp "$LOGO/preview-icon.png" "$LOGO/AppIcon.appiconset/icon_1024.png"
for s in 16 32 64 128 256 512; do
  sips -z $s $s "$LOGO/preview-icon.png" --out "$LOGO/AppIcon.appiconset/icon_$s.png" >/dev/null
done
rm -rf "$ASSETS/AppIcon.appiconset"
cp -R "$LOGO/AppIcon.appiconset" "$ASSETS/AppIcon.appiconset"

# Header marks (PNG @1x/@2x/@3x, 584x680 viewBox scaled to 96pt high)
for variant in day night; do
  name=$([[ $variant == day ]] && echo Day || echo Night); set_dir="$ASSETS/LogoMark$name.imageset"
  mkdir -p "$set_dir"
  for scale in 1 2 3; do
    h=$((96 * scale)); w=$((h * 584 / 680))
    tmp="$LOGO/.mark-$variant.html"
    printf '<!doctype html><body style="margin:0"><img src="janus-mark-%s.svg" style="width:%spx;height:%spx;display:block">' \
      "$variant" "$w" "$h" > "$tmp"
    shot "$tmp" "$set_dir/mark@${scale}x.png" "$w,$h"
    rm -f "$tmp"
  done
  cat > "$set_dir/Contents.json" <<EOF
{
  "images" : [
    { "idiom" : "universal", "scale" : "1x", "filename" : "mark@1x.png" },
    { "idiom" : "universal", "scale" : "2x", "filename" : "mark@2x.png" },
    { "idiom" : "universal", "scale" : "3x", "filename" : "mark@3x.png" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
EOF
done
echo "Icons and marks updated in $ASSETS"
