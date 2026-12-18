#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
  echo "This browser builds on macOS only." >&2; exit 1
fi
if ! xcrun --find clang >/dev/null 2>&1; then
  echo "Install Apple's command line tools first: xcode-select --install" >&2; exit 1
fi
sdk="$(xcrun --sdk macosx --show-sdk-path)"
out="$PWD/build/Still.app"
# Stage in a new directory; never mix results with a previous build.
mkdir -p build
stage="$(mktemp -d "$PWD/build/.still.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Still.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp Resources/*.json "$app/Contents/Resources/"
xcrun --sdk macosx clang -isysroot "$sdk" -mmacosx-version-min=12.0 \
  -arch arm64 -arch x86_64 -Os -fobjc-arc -Wall -Wextra \
  -framework Cocoa -framework WebKit -o "$app/Contents/MacOS/Still" main.m
/usr/bin/strip -x "$app/Contents/MacOS/Still"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --entitlements Still.entitlements "$app"
codesign --verify --strict "$app"
# WebKit validates the actual compiled local blocking rules before delivery.
"$app/Contents/MacOS/Still" --self-test
rm -rf "$out"
mv "$app" "$out"
echo
echo "Built: $out"
lipo -archs "$out/Contents/MacOS/Still"
du -sh "$out"
echo "Run: open \"$out\""
