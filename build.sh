#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

if [[ "$(uname -s)" != 'Darwin' ]]; then
  echo "请在 macOS 或 GitHub Actions 的 macOS runner 构建。" >&2
  exit 1
fi

app='dist/BerneseDesktopPet.app'
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp Assets/*.png "$app/Contents/Resources/"
build_dir="$(mktemp -d)"
trap 'rm -rf "$build_dir"' EXIT

for arch in arm64 x86_64; do
  xcrun swiftc -O -target "${arch}-apple-macos12.0" -framework AppKit \
    Sources/main.swift -o "$build_dir/$arch"
done
xcrun lipo -create "$build_dir/arm64" "$build_dir/x86_64" \
  -output "$app/Contents/MacOS/BerneseDesktopPet"
xcrun lipo -verify_arch arm64 x86_64 "$app/Contents/MacOS/BerneseDesktopPet"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" dist/BerneseDesktopPet-mac.zip
