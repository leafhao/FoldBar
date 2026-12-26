#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dmg=${1:-.build/release/FoldBar.dmg}
hdiutil verify "$dmg"
mountpoint=$(mktemp -d)
diskutil image attach --readOnly --nobrowse --mountPoint "$mountpoint" "$dmg"
trap 'diskutil eject "$mountpoint" >/dev/null' EXIT
app="$mountpoint/FoldBar.app"
test "$(readlink "$mountpoint/Applications")" = /Applications
test -s "$mountpoint/.DS_Store"
test -s "$mountpoint/.background.tiff"
cmp Resources/Info.plist "$app/Contents/Info.plist"
for arch in arm64 x86_64; do
    xcrun lipo "$app/Contents/MacOS/FoldBar" -verify_arch "$arch"
done
codesign --verify --deep --strict --all-architectures --verbose=2 "$app"
