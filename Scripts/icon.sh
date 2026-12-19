#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/ModuleCache
swiftc -module-cache-path .build/ModuleCache Scripts/Icon.swift -o .build/BuildIcon
.build/BuildIcon
iconutil --convert icns --output .build/Dodori.icns .build/Dodori.iconset
cp .build/Dodori.icns Dodori/Resources/Dodori.icns
