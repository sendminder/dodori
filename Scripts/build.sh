#!/bin/bash
# Build a self-contained macOS Universal app with local ad-hoc signing.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build dist
xcodebuild -project Dodori.xcodeproj -scheme Dodori -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$PWD/.build/Xcode" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- build
product=".build/Xcode/Build/Products/Release/Dodori.app"
codesign --verify --deep --strict "$product"
lipo "$product/Contents/MacOS/Dodori" -verify_arch arm64 x86_64
test -s "$product/Contents/Resources/Dodori.icns"
test -s "$product/Contents/Resources/Moon.png"
cmp LICENSE "$product/Contents/Resources/LICENSE"
cmp THIRD_PARTY_NOTICES.md "$product/Contents/Resources/THIRD_PARTY_NOTICES.md"
for folder in Dodori/Resources/*.lproj; do
    for table in Localizable InfoPlist; do
        file="$product/Contents/Resources/$(basename "$folder")/$table.strings"
        test -s "$file"
        plutil -lint "$file"
    done
done
staging=$(mktemp -d "$PWD/.build/release.XXXXXX")
trap 'rm -rf "$staging"' EXIT
ditto "$product" "$staging/도돌이.app"
ditto -c -k --keepParent --sequesterRsrc "$staging/도돌이.app" "$staging/Dodori-macOS.zip"
if [[ -d dist/도돌이.app ]]; then
    mv dist/도돌이.app "$staging/previous.app"
fi
mv "$staging/도돌이.app" dist/도돌이.app
mv "$staging/Dodori-macOS.zip" dist/Dodori-macOS.zip
codesign --verify --deep --strict dist/도돌이.app
printf '\nBuilt %s/dist/도돌이.app\n' "$PWD"
