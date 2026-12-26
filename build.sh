#!/bin/zsh
# Construit Drawer.app, la signe ; avec --install, remplace celle d'/Applications et la relance.
# Avec --release : appli pour Intel et Apple Silicon, et build/Drawer.zip et build/Drawer.dmg à joindre à une Release GitHub.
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

rm -rf build/Drawer.iconset && mkdir build/Drawer.iconset
icon() {   # taille, nom : jusqu'à 32 pixels, un dessin plus simple, qui reste lisible
  local from=icon.png; [[ $1 -gt 32 ]] || from=icon-small.png
  sips -z $1 $1 docs/$from --out build/Drawer.iconset/icon_$2.png >/dev/null
}
for s in 16 32 128 256 512; do
  icon $s ${s}x${s}
  icon $((s*2)) ${s}x${s}@2x
done
iconutil -c icns build/Drawer.iconset -o build/Drawer.icns
cp build/Drawer.icns "$APP/Contents/Resources/"

# Signature stable si un certificat « Apple Development » existe (l’accessibilité survit aux mises à jour), sinon ad hoc.
# (`echo -` n'écrit rien en zsh, et `grep -q` peut faire échouer le tube sous pipefail.)
# Une version publiée est signée par tools/sign.sh : un certificat Apple mettrait le nom de son propriétaire dans la signature.
ID=-
if [[ "$MODE" != "--release" ]] && security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" >/dev/null; then
  ID="Apple Development"
fi
if [[ "$MODE" == "--release" && -f ~/.secrets/apps/signature.p12 ]]; then tools/sign.sh "$APP"
else codesign --force --options runtime --sign "$ID" "$APP"; fi

if [[ "$MODE" == "--release" ]]; then
  rm -f build/Drawer.zip
  ditto -c -k --keepParent "$APP" build/Drawer.zip
  python3 -m venv build/tools
  build/tools/bin/pip -q --disable-pip-version-check install dmgbuild==1.6.5
  build/tools/bin/dmgbuild -s tools/dmg.py Drawer build/Drawer.dmg >/dev/null
  echo "build/Drawer.zip et build/Drawer.dmg prêts."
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
