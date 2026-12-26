#!/bin/bash
# Stop at the first error, and work from this script's folder.
set -e
cd "$(dirname "$0")"
# Find Apple's build tools and this Mac's chip type.
SDK="$(xcrun --show-sdk-path)"
ARCH="$(uname -m)"
OUT="build/PinkMatrix.saver/Contents"
# Make a clean .saver folder structure.
rm -rf build
mkdir -p "$OUT/MacOS"
cp Info.plist "$OUT/"
# Add the thumbnail pictures shown in Screen Saver settings.
mkdir -p "$OUT/Resources"
cp thumbnail.png thumbnail@2x.png "$OUT/Resources/"
# Compile the Swift code.
swiftc -parse-as-library -wmo -emit-object -module-name PinkMatrix \
  -target "$ARCH-apple-macos14.0" -runtime-compatibility-version none \
  PinkMatrixView.swift -o build/PinkMatrix.o
# Link it into a loadable bundle.
clang -bundle -arch "$ARCH" -mmacosx-version-min=14.0 -isysroot "$SDK" \
  -L"$SDK/usr/lib/swift" \
  -L"$(dirname "$(xcrun --find swiftc)")/../lib/swift/macosx" -framework ScreenSaver -framework AppKit \
  build/PinkMatrix.o -o "$OUT/MacOS/PinkMatrix"
# Sign it for use on this Mac, then open it to install.
codesign --force --sign - build/PinkMatrix.saver
# Close any old copy still running, so macOS loads the new one.
killall legacyScreenSaver "System Settings" 2>/dev/null || true
open build/PinkMatrix.saver
