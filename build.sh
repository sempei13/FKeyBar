#!/bin/bash
# Builds FKeyBar as a Universal app (Intel + Apple Silicon) plus thin single-arch copies.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf build dist && mkdir -p build dist
for arch in x86_64 arm64; do
  swiftc -O -target "$arch-apple-macos13.0" \
    -import-objc-header Sources/Bridging.h \
    Sources/main.swift -o "build/FKeyBar-$arch"
done
lipo -create build/FKeyBar-x86_64 build/FKeyBar-arm64 -output build/FKeyBar-universal

make_app() { # $1 = binary, $2 = output .app path
  mkdir -p "$2/Contents/MacOS"
  cp Info.plist "$2/Contents/Info.plist"
  cp "$1" "$2/Contents/MacOS/FKeyBar"
  codesign --force --sign - "$2"
}
make_app build/FKeyBar-universal "dist/FKeyBar.app"
mkdir -p dist/Intel dist/AppleSilicon
make_app build/FKeyBar-x86_64 "dist/Intel/FKeyBar.app"
make_app build/FKeyBar-arm64  "dist/AppleSilicon/FKeyBar.app"
lipo -info dist/FKeyBar.app/Contents/MacOS/FKeyBar dist/Intel/FKeyBar.app/Contents/MacOS/FKeyBar dist/AppleSilicon/FKeyBar.app/Contents/MacOS/FKeyBar
