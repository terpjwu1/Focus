#!/bin/sh
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ADHD Focus.app"
BUILD_DIR="$ROOT/.build/apple/Products/Release"
APP_DIR="$ROOT/dist/$APP_NAME"

cd "$ROOT"
swift build -c release --arch arm64 --arch x86_64

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BUILD_DIR/ADHDFocus" "$APP_DIR/Contents/MacOS/ADHDFocus"
cp "$ROOT/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
cp "$ROOT/Sources/ADHDFocus/Resources/block.html" "$APP_DIR/Contents/Resources/block.html"
cp "$ROOT/Sources/ADHDFocus/Resources/adhd-focus-hosts.sh" "$APP_DIR/Contents/Resources/adhd-focus-hosts.sh"
chmod +x "$APP_DIR/Contents/MacOS/ADHDFocus" "$APP_DIR/Contents/Resources/adhd-focus-hosts.sh"

codesign --force --sign - "$APP_DIR"

echo "$APP_DIR"
