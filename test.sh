#!/bin/bash
set -eu
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/build/cache}"
mkdir -p build/samples
swiftc -O -target "$(uname -m)-apple-macos14" Sources/Engine.swift Tests/Trajectories.swift Tests/main.swift -o build/check
build/check build/samples
