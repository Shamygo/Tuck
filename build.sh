#!/bin/zsh
# Builds Tuck.app into build/.
#   ./build.sh                 for this Mac
#   UNIVERSAL=1 ./build.sh     for Apple silicon and Intel
#   SIGN_ID=<identity>         choose a signing identity ("-" signs ad hoc)
set -e
cd "${0:A:h}"
app=build/Tuck.app
rm -rf build && mkdir -p $app/Contents/{MacOS,Resources}
cp Info.plist $app/Contents/
cp Icon/Tuck.icns $app/Contents/Resources/   # made by Icon/make.sh

archs=($(uname -m)); [[ -n $UNIVERSAL ]] && archs=(arm64 x86_64)
for arch in $archs; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos14.0" Sources/*.swift -o build/Tuck-$arch
done
lipo -create build/Tuck-* -output $app/Contents/MacOS/Tuck
rm build/Tuck-*

# A real identity keeps the Accessibility permission valid across rebuilds; ad hoc does not.
id=${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/[0-9]+\)/{print $2; exit}')}
codesign --force --options runtime --timestamp=none --sign "${id:--}" $app
codesign --verify --strict $app && echo "Built $app"
