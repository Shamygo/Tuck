#!/bin/zsh
# Redraws Tuck.icns from draw.swift.
set -e
cd "${0:A:h}"
tmp=$(mktemp -d); set=$tmp/Tuck.iconset; mkdir $set
swiftc draw.swift -o $tmp/draw
for s in 16 32 128 256 512; do $tmp/draw $set/icon_${s}x${s}.png $s & $tmp/draw $set/icon_${s}x${s}@2x.png $((s*2)) & done; wait
iconutil -c icns $set -o Tuck.icns
rm -rf $tmp
