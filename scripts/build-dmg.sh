#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP_DIR="$ROOT/dist/KeepAlive.app"
STAGING_DIR="$ROOT/dist/.dmg-staging"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_DIR/Contents/Info.plist")
DMG_PATH="$ROOT/dist/KeepAlive-$VERSION.dmg"

cleanup() {
	rm -rf "$STAGING_DIR"
}
trap cleanup EXIT HUP INT TERM

rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR"
cp -R "$APP_DIR" "$STAGING_DIR/KeepAlive.app"
ln -s /Applications "$STAGING_DIR/Applications"

hdiutil create \
	-volname "KeepAlive" \
	-srcfolder "$STAGING_DIR" \
	-ov \
	-format UDZO \
	"$DMG_PATH"

echo "Built $DMG_PATH"