#!/bin/zsh
# Signe une version à publier avec un certificat fait maison, toujours le même et sans nom de personne :
# macOS reconnaît la même appli d'une version à l'autre, et garde l'autorisation de coller.
# Le certificat reste hors du dépôt ; il passe par un trousseau temporaire.
set -euo pipefail
P12=~/.secrets/apps/signature.p12
T=$(mktemp -d); K=$T/sign.keychain; PASS=$(uuidgen)
trap 'security delete-keychain "$K" 2>/dev/null || true; rm -rf "$T"' EXIT
security create-keychain -p "$PASS" "$K"
security unlock-keychain -p "$PASS" "$K"
security import "$P12" -k "$K" -P drawer -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$PASS" "$K" >/dev/null 2>&1
HASH=$(security find-certificate -Z "$K" | awk '/SHA-1/ {print $3}')
codesign --force --options runtime --keychain "$K" --sign "$HASH" "$1"
codesign --verify --strict "$1"
