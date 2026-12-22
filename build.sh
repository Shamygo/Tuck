#!/bin/zsh
# Builds Tuck.app next to this script. Set SIGN_ID to choose a signing identity.
set -e
cd "${0:A:h}"
rm -rf build && mkdir -p build/Tuck.app/Contents/{MacOS,Resources}
cp Info.plist build/Tuck.app/Contents/
cp Icon/Tuck.icns build/Tuck.app/Contents/Resources/   # made by Icon/make.sh
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o build/Tuck.app/Contents/MacOS/Tuck
# A real identity keeps the Accessibility permission valid across rebuilds; "-" (ad hoc) does not.
ID=${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/[0-9]+\)/{print $2; exit}')}
codesign --force --options runtime --timestamp=none --sign "${ID:--}" build/Tuck.app
codesign --verify --strict build/Tuck.app && echo "Built build/Tuck.app"
