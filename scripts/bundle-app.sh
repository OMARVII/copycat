#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/Copycat.app"

echo "Building release binary ($(uname -m))..."
swift build -c release --package-path "$ROOT" "$@"
BIN_DIR="$(swift build -c release --package-path "$ROOT" --show-bin-path "$@")"
BIN_PATH="$BIN_DIR/Copycat"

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

# Copy only the active Copycat SwiftPM resource bundle (never stale bundles from earlier package names)
for bundle in "$BIN_DIR"/Copycat_*.bundle; do
  if [ -d "$bundle" ]; then
    cp -R "$bundle" "$APP_DIR/Contents/Resources/"
  fi
done

codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true

echo "Done: $APP_DIR"
du -sh "$APP_DIR"
