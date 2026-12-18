#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/build/cache}"
mkdir -p build/Scrolla.iconset
swiftc Sources/CaptureMark.swift Tools/main.swift -o build/draw-icons
build/draw-icons build/Scrolla.iconset --preview
iconutil -c icns -o Scrolla.icns build/Scrolla.iconset
