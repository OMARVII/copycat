#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/Copycat.app"
BIN_PATH="$ROOT/.build/release/Copycat"

echo "Building release ARM64 binary..."
swift build -c release --package-path "$ROOT" "$@"

echo "Packaging $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources/Fonts"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/Copycat"
strip -x "$APP_DIR/Contents/MacOS/Copycat" 2>/dev/null || true
cp "$ROOT/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT/Resources/Fonts/"*.ttf "$APP_DIR/Contents/Resources/Fonts/"
if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi
if [ -f "$ROOT/Resources/CopycatMark.png" ]; then
  cp "$ROOT/Resources/CopycatMark.png" "$APP_DIR/Contents/Resources/CopycatMark.png"
fi

# Copy SwiftPM resource bundle if generated alongside the release binary
for bundle in "$ROOT/.build/release/"*.bundle; do
  if [ -d "$bundle" ]; then
    cp -R "$bundle" "$APP_DIR/Contents/Resources/"
  fi
done

codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true

echo "Done: $APP_DIR"
du -sh "$APP_DIR"
