#!/bin/bash
# Installs or updates Tuck from its latest GitHub release.
#   curl -fsSL https://raw.githubusercontent.com/Shamygo/Tuck/main/install.sh | bash
# Set TUCK_DIR to install somewhere other than Applications.
set -euo pipefail

main() {
  local url="https://github.com/Shamygo/Tuck/releases/latest/download"
  [ "$(uname)" = Darwin ] || { echo "Tuck only runs on macOS."; exit 1; }
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || { echo "Tuck needs macOS 14 or later."; exit 1; }

  local dir="${TUCK_DIR:-/Applications}"
  if [ ! -w "$dir" ]; then dir="$HOME/Applications"; mkdir -p "$dir"; fi

  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  echo "Downloading Tuck..."
  curl -fsSL "$url/Tuck.zip" -o "$tmp/Tuck.zip"
  curl -fsSL "$url/Tuck.zip.sha256" -o "$tmp/Tuck.zip.sha256"
  (cd "$tmp" && shasum -a 256 -c Tuck.zip.sha256 >/dev/null) || { echo "The download is damaged. Please try again."; exit 1; }
  ditto -x -k "$tmp/Tuck.zip" "$tmp/app"
  codesign --verify --strict "$tmp/app/Tuck.app"

  if [ -z "${TUCK_DIR:-}" ]; then pkill -x Tuck || true; sleep 1; fi
  rm -rf "$dir/Tuck.app"
  ditto "$tmp/app/Tuck.app" "$dir/Tuck.app"
  echo "Installed $dir/Tuck.app"

  if [ -z "${TUCK_DIR:-}" ]; then open "$dir/Tuck.app"; fi
  echo "Next: turn on Tuck in System Settings > Privacy & Security > Accessibility."
  echo "If you're updating and it stops working, remove Tuck from that list with the - button, then add it again."
}
main
