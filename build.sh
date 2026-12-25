#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="3MF Manager.app"
res="$app/Contents/Resources"
mkdir -p "$res" "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
cp Web/index.html Web/style.css Web/mark.svg "$res"
if [[ ! -x node_modules/.bin/esbuild ]]; then npm ci --no-fund --no-audit; fi
node_modules/.bin/esbuild Web/app.js --bundle --minify --outfile="$res/app.js"
cp node_modules/three/LICENSE "$res/Three-LICENSE.txt"
flags=(-std=c++17 -O2 -fobjc-arc -mmacosx-version-min=13.0 -I"$(xcrun --sdk macosx --show-sdk-path)/usr/include/libxml2" -framework Cocoa -framework ImageIO -lxml2 -larchive)
if [[ ${1:-} == test ]]; then
  tests=$(mktemp -d)
  trap 'rm -rf "$tests"' EXIT
  clang++ "${flags[@]}" Sources/{Library,Mesh}.mm Tests/Test.mm -o "$tests/check"
  "$tests/check" "$2"
fi
clang++ "${flags[@]}" -framework WebKit Sources/*.mm -o "$app/Contents/MacOS/3MFManager"
if [[ ! -f AppIcon.icns || Web/mark.svg -nt AppIcon.icns || Sources/Icon.swift -nt AppIcon.icns ]]; then
  icons=$(mktemp -d)
  mkdir "$icons/AppIcon.iconset"
  swift Sources/Icon.swift "$icons/AppIcon.iconset"
  iconutil -c icns "$icons/AppIcon.iconset" -o AppIcon.icns
  rm -rf "$icons"
fi
cp AppIcon.icns "$res"
codesign --force --sign - "$app"
