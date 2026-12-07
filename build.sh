#!/bin/zsh
# Construit Drawer.app, la signe ; avec --install, remplace celle d'/Applications et la relance.
# Avec --release : appli pour Intel et Apple Silicon, signée ad hoc, et build/Drawer.zip à joindre à une Release GitHub.
set -euo pipefail
cd "$(dirname "$0")"
MODE="${1:-}"

ARCHS=()
[[ "$MODE" == "--release" ]] && ARCHS=(--arch arm64 --arch x86_64)
swift build -c release $ARCHS
BIN="$(swift build -c release $ARCHS --show-bin-path)/Drawer" # le dossier change selon la version de Swift
APP=build/Drawer.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

if [[ ! -f build/Drawer.icns || tools/icon.swift -nt build/Drawer.icns ]]; then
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
# Une version publiée reste ad hoc : un certificat mettrait le nom de son propriétaire dans la signature.
ID=-
if [[ "$MODE" != "--release" ]] && security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" >/dev/null; then
  ID="Apple Development"
fi
codesign --force --options runtime --sign "$ID" "$APP"

if [[ "$MODE" == "--release" ]]; then
  rm -f build/Drawer.zip
  ditto -c -k --keepParent "$APP" build/Drawer.zip
  echo "build/Drawer.zip prêt."
fi

if [[ "$MODE" == "--install" ]]; then
  BIN=/Applications/Drawer.app/Contents/MacOS/Drawer
  OLD=$(pgrep -f "^$BIN$" || true)
  osascript -e 'with timeout of 5 seconds' -e 'quit app "Drawer"' -e 'end timeout' 2>/dev/null || true
  sleep 1
  # Si Drawer n'a pas répondu, on arrête ce processus-là (numéro exact) : sinon `open` ne fait que montrer l'ancienne version.
  for p in $OLD; do kill -0 "$p" 2>/dev/null && kill "$p"; done
  sleep 1
  rm -rf /Applications/Drawer.app
  cp -R "$APP" /Applications/
  open /Applications/Drawer.app
  sleep 1
  NEW=$(pgrep -f "^$BIN$" || true)
  if [[ -z "$NEW" || "$NEW" == "$OLD" ]]; then echo "Drawer n'a pas été relancé." >&2; exit 1; fi
  echo "Installée et relancée."
fi
