#!/bin/bash
# Scripts/make_dmg.sh — packages the app as a drag-to-install DMG, building it first.
# Usage: bash Scripts/make_dmg.sh [--no-build]   (--no-build packages .build/OkTally.app as it is)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
APP_BUNDLE=".build/OkTally.app"
DMG=".build/OkTally-${VERSION}.dmg"
STAGING=".build/dmg-staging"

[ "${1:-}" = "--no-build" ] || bash Scripts/build_app.sh

rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
ditto "$APP_BUNDLE" "$STAGING/OkTally.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create -volname "OkTally ${VERSION}" -srcfolder "$STAGING" -ov -format UDZO "$DMG" > /dev/null
rm -rf "$STAGING"
echo "Created $DMG"
