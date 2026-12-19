#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/ModuleCache
Scripts/test-fixtures.sh
for folder in Dodori/Resources/*.lproj; do
    ditto "$folder" ".build/$(basename "$folder")"
done
swiftc -whole-module-optimization -Onone -D DODORI_TESTS -parse-as-library -module-cache-path .build/ModuleCache \
  -target "$(uname -m)-apple-macos14" Dodori/Core/*.swift Dodori/Audio/*.swift Dodori/UI/DragDrop.swift Tests/*.swift -o .build/DodoriTests
.build/DodoriTests "$@"
