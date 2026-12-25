#!/bin/bash
set -eu
: "${MODELS:?Pass a scratch directory of example files}"
testdir=$(mktemp -d)
trap 'rm -rf "$testdir"' EXIT
cp -R "3MF Manager.app" "$testdir/Test.app"
exe="$testdir/Test.app/Contents/MacOS/3MFManager"
clang++ -DUI_TEST -std=c++17 -O1 -fobjc-arc -mmacosx-version-min=13.0 -I"$(xcrun --sdk macosx --show-sdk-path)/usr/include/libxml2" -framework Cocoa -framework ImageIO -lxml2 -larchive -framework WebKit Sources/*.mm -o "$exe"
codesign --force --sign - "$testdir/Test.app"
"$exe"
