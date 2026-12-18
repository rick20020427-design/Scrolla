#!/bin/bash
set -eu
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/build/cache}"
target="${1:-build/Scrolla.app}"
dir=$(mktemp -d)
trap 'rm -rf -- "$dir"' EXIT
app="$dir/Scrolla.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -X Info.plist "$app/Contents/"
cp -X Scrolla.icns Practice.html "$app/Contents/Resources/"
swiftc -O -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o "$app/Contents/MacOS/Scrolla"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
mkdir -p "$(dirname "$target")"
ditto --norsrc "$app" "$target"
codesign --verify "$target"
