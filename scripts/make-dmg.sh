#!/bin/bash
# Builds build/NixTalk-<version>.dmg from build/NixTalk.app (runs ./build.sh first if needed).
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(tr -d '[:space:]' < VERSION)
[ -d build/NixTalk.app ] || ./build.sh
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R build/NixTalk.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
OUT="build/NixTalk-$VERSION.dmg"
rm -f "$OUT"
hdiutil create -volname "NixTalk" -srcfolder "$STAGE" -ov -format UDZO "$OUT" >/dev/null
echo "Done: $OUT ($(du -sh "$OUT" | awk '{print $1}'))"
shasum -a 256 "$OUT"
