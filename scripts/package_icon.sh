#!/bin/bash
# scripts/package_icon.sh - Create macOS AppIcon.icns from PNG

set -e

# Change directory to the root of the project
CDPATH="" cd -- "$(dirname -- "$0")/.."

if [ ! -f "AppIcon.png" ]; then
    echo "AppIcon.png not found in the root directory."
    exit 1
fi

echo "=== Resizing icons and creating iconset ==="
mkdir -p AppIcon.iconset

# Standard resolutions & Retina double-pixel variants
sips -s format png -z 16 16     AppIcon.png --out AppIcon.iconset/icon_16x16.png >/dev/null
sips -s format png -z 32 32     AppIcon.png --out AppIcon.iconset/icon_16x16@2x.png >/dev/null
sips -s format png -z 32 32     AppIcon.png --out AppIcon.iconset/icon_32x32.png >/dev/null
sips -s format png -z 64 64     AppIcon.png --out AppIcon.iconset/icon_32x32@2x.png >/dev/null
sips -s format png -z 128 128   AppIcon.png --out AppIcon.iconset/icon_128x128.png >/dev/null
sips -s format png -z 256 256   AppIcon.png --out AppIcon.iconset/icon_128x128@2x.png >/dev/null
sips -s format png -z 256 256   AppIcon.png --out AppIcon.iconset/icon_256x256.png >/dev/null
sips -s format png -z 512 512   AppIcon.png --out AppIcon.iconset/icon_256x256@2x.png >/dev/null
sips -s format png -z 512 512   AppIcon.png --out AppIcon.iconset/icon_512x512.png >/dev/null
sips -s format png -z 1024 1024 AppIcon.png --out AppIcon.iconset/icon_512x512@2x.png >/dev/null

echo "=== Compiling iconset to .icns ==="
iconutil -c icns AppIcon.iconset

echo "=== Placing AppIcon.icns in resources ==="
mkdir -p src/Resources
mv AppIcon.icns src/Resources/AppIcon.icns

# Clean up
rm -rf AppIcon.iconset
rm -f AppIcon.png

echo "AppIcon.icns successfully generated at src/Resources/AppIcon.icns!"
exit 0
