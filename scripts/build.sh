#!/bin/bash
# Builds "build/Local Chat AI.app". Needs only Apple's command line tools.
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/Local Chat AI.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/cache build/icon.iconset
if [ ! -f build/AppIcon.icns ]; then
  swiftc -module-cache-path build/cache scripts/icon.swift -o build/icon
  build/icon build/icon.iconset
  iconutil -c icns build/icon.iconset -o build/AppIcon.icns
fi
swiftc -O -parse-as-library -swift-version 5 -module-cache-path build/cache -target "$(uname -m)-apple-macosx14.0" \
  app/*.swift -o "$app/Contents/MacOS/LocalChatAI"
cp engine/engine.py engine/sheet.py build/AppIcon.icns "$app/Contents/Resources/"
cp app/Info.plist "$app/Contents/"
codesign --force --sign - "$app"  # signed for this Mac only
codesign --verify --deep --strict "$app"
echo "Built $app"
