#!/bin/bash
# Installs the latest Drawer release into /Applications and opens it.
#   curl -fsSL https://raw.githubusercontent.com/Drayk0/drawer/main/install.sh | bash
set -euo pipefail

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

echo "Downloading Drawer…"
curl -fsSL -o "$tmp/Drawer.zip" https://github.com/Drayk0/drawer/releases/latest/download/Drawer.zip
ditto -x -k "$tmp/Drawer.zip" "$tmp"
[ -d "$tmp/Drawer.app" ] || { echo "The download does not contain Drawer.app." >&2; exit 1; }

pkill -x Drawer 2>/dev/null || true # a running copy would keep the old version in memory
rm -rf /Applications/Drawer.app
mv "$tmp/Drawer.app" /Applications/
open /Applications/Drawer.app
echo "Drawer is installed in /Applications. Press Option-V to open it."
