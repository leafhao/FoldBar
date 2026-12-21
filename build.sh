#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export MACOSX_DEPLOYMENT_TARGET=27.0
out=.build/FoldBar.app/Contents
vendor=Vendor/HiddenBar
mkdir -p "$out"/{Resources,MacOS} .build/FoldBar.iconset
cp Resources/Info.plist "$out/"
cp "$vendor/LICENSE" "$out/Resources/HiddenBar-LICENSE.txt"
if [[ ! -e "$out/Resources/FoldBar.icns" || Scripts/Icon.swift -nt "$out/Resources/FoldBar.icns" ]]; then
    xcrun swift Scripts/Icon.swift .build/FoldBar.iconset
    iconutil -c icns .build/FoldBar.iconset -o "$out/Resources/FoldBar.icns"
fi
xcrun clang -fobjc-arc -fmodules -DHIDDENBAR_NATIVE_VISIBILITY=1 -c "$vendor/HBNativeVisibilityShim.m" -o .build/bridge.o
xcrun swiftc -O -whole-module-optimization -import-objc-header "$vendor/HBNativeVisibilityShim.h" Sources/*.swift "$vendor"/*.swift .build/bridge.o -o "$out/MacOS/FoldBar"
codesign --force --sign "${SIGN_IDENTITY:--}" .build/FoldBar.app
codesign --verify --deep --strict .build/FoldBar.app
