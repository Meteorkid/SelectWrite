#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
CONFIGURATION=Release ./scripts/build.sh

APP="$ROOT/build/DerivedData/Build/Products/Release/SelectionTranslator.app"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
DIST="$ROOT/dist"
mkdir -p "$DIST"

ditto -c -k --norsrc --keepParent "$APP" "$DIST/SelectWrite-$VERSION.zip"
zip -qr "$DIST/SelectWrite-$VERSION-source.zip" \
  Sources Tests scripts Support project.yml README.md CHANGELOG.md docs browser-extension \
  LICENSE PRIVACY.md appcast.xml \
  -x '*.DS_Store' '*/xcuserdata/*' '*.xcuserstate'
echo "Packaged:"
ls -lh "$DIST"
