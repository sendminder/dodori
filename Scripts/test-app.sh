#!/bin/bash
# A standalone test window for macOS sessions with Audio Units enabled.
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/DodoriTests.app"
mkdir -p .build/ModuleCache "$app/Contents/MacOS"
Scripts/test-fixtures.sh
swiftc -whole-module-optimization -Onone -D TEST_APP -D DODORI_TESTS -parse-as-library -module-cache-path .build/ModuleCache \
  -target "$(uname -m)-apple-macos14" Dodori/Core/*.swift Dodori/Audio/*.swift Dodori/UI/DragDrop.swift Tests/*.swift -o "$app/Contents/MacOS/DodoriTests"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>DodoriTests</string>
<key>CFBundleIdentifier</key><string>local.dodori.audio.tests</string>
<key>CFBundleName</key><string>DodoriTests</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
ditto .build/AudioFixtures "$app/Contents/Resources/AudioFixtures"
for folder in Dodori/Resources/*.lproj; do
    ditto "$folder" "$app/Contents/Resources/$(basename "$folder")"
done
codesign --force --sign - "$app"
