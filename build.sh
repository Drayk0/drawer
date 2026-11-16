#!/bin/zsh
# Construit Drawer.app, la signe ; avec --install, remplace celle d'/Applications et la relance.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
APP=build/Drawer.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Drawer "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

if [[ ! -f build/Drawer.icns ]]; then
  swift tools/icon.swift build/icon.png
  rm -rf build/Drawer.iconset && mkdir build/Drawer.iconset
  for s in 16 32 128 256 512; do
    sips -z $s $s build/icon.png --out build/Drawer.iconset/icon_${s}x${s}.png >/dev/null
    sips -z $((s*2)) $((s*2)) build/icon.png --out build/Drawer.iconset/icon_${s}x${s}@2x.png >/dev/null
  done
  iconutil -c icns build/Drawer.iconset -o build/Drawer.icns
fi
cp build/Drawer.icns "$APP/Contents/Resources/"

# Signature stable si un certificat « Apple Development » existe (l’accessibilité survit aux mises à jour), sinon ad hoc.
# (`echo -` n'écrit rien en zsh, et `grep -q` peut faire échouer le tube sous pipefail.)
ID=-
if security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" >/dev/null; then
  ID="Apple Development"
fi
codesign --force --options runtime --sign "$ID" "$APP"

if [[ "${1:-}" == "--install" ]]; then
  osascript -e 'quit app "Drawer"' 2>/dev/null || true
  sleep 1
  rm -rf /Applications/Drawer.app
  cp -R "$APP" /Applications/
  open /Applications/Drawer.app
  echo "Installée et relancée."
fi
