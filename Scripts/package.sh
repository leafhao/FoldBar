#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export MACOSX_DEPLOYMENT_TARGET=27.0
out=.build/release
mkdir -p "$out"
xcrun swiftc Sources/Policy.swift Tests/main.swift -o "$out/tests"
"$out/tests"
xcrun swiftc Sources/Policy.swift Sources/MenuAccess.swift Tests/AccessTests.swift -o "$out/access-tests"
"$out/access-tests"
xcrun swiftc Sources/Policy.swift Sources/DeviceSymbols.swift Tests/DeviceSymbolsTests.swift -o "$out/symbol-tests"
"$out/symbol-tests"

rm -rf "$out/FoldBar.app"
ARCHS="arm64 x86_64" BUILD_DIR="$out" ./build.sh
xcrun swift Scripts/DMGBackground.swift "$out"
python3 -m venv .build/dmg-env
.build/dmg-env/bin/python -m pip install --disable-pip-version-check --index-url https://pypi.org/simple --require-hashes --only-binary=:all: -r Scripts/dmg-requirements.txt
rm -f "$out/FoldBar.dmg" "$out/FoldBar.dmg.sha256"
.build/dmg-env/bin/dmgbuild -s Scripts/dmg-settings.py FoldBar "$out/FoldBar.dmg"
./Scripts/verify-dmg.sh "$out/FoldBar.dmg"
(cd "$out" && shasum -a 256 FoldBar.dmg | tee FoldBar.dmg.sha256)
