#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BUILD_DIR="$ROOT/.build/release"
APP_DIR="$ROOT/dist/KeepAlive.app"
SIGNING_IDENTITY=${CODE_SIGN_IDENTITY:-}

if [ -z "$SIGNING_IDENTITY" ]; then
	SIGNING_IDENTITY=$(security find-identity -v -p codesigning \
		| sed -n 's/.*"\(.*\)"/\1/p' \
		| head -n 1)
fi

if [ -z "$SIGNING_IDENTITY" ]; then
	echo "No code-signing identity found. Set CODE_SIGN_IDENTITY to an Apple Development or Developer ID identity." >&2
	exit 1
fi

cd "$ROOT"
swift build -c release

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BUILD_DIR/KeepAlive" "$APP_DIR/Contents/MacOS/KeepAlive"
cp "$ROOT/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
chmod 755 "$APP_DIR/Contents/MacOS/KeepAlive"

codesign --force --deep --options runtime --timestamp=none --sign "$SIGNING_IDENTITY" "$APP_DIR"
echo "Built $APP_DIR"