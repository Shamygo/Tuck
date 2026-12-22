#!/bin/zsh
# Makes the files for a GitHub release in dist/: a disk image, a zip for install.sh, and the zip's checksum.
set -e
cd "${0:A:h}"
# Ad hoc on purpose: a personal certificate would put its owner's details in the download.
UNIVERSAL=1 SIGN_ID=- ./build.sh
rm -rf dist && mkdir -p dist/dmg
ditto -c -k --norsrc --noextattr --keepParent build/Tuck.app dist/Tuck.zip
(cd dist && shasum -a 256 Tuck.zip > Tuck.zip.sha256)
ditto --norsrc --noextattr build/Tuck.app dist/dmg/Tuck.app
ln -s /Applications dist/dmg/Applications
hdiutil create -quiet -volname Tuck -srcfolder dist/dmg -format UDZO dist/Tuck.dmg
rm -r dist/dmg
ls -lh dist
