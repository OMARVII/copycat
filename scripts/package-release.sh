#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-0.4.0}"
ARCH="$(uname -m)"
OUT_DIR="$ROOT/release"
APP_DIR="$ROOT/Copycat.app"
ZIP_NAME="Copycat-${VERSION}-macos-${ARCH}.zip"
DMG_NAME="Copycat-${VERSION}-macos-${ARCH}.dmg"

echo "1/4 Building release bundle..."
"$ROOT/scripts/bundle-app.sh"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_DIR/Contents/Info.plist"
codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true

mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR/$ZIP_NAME" "$OUT_DIR/$DMG_NAME" "$OUT_DIR/SHA256SUMS.txt"

echo "2/4 Creating ZIP archive ($ZIP_NAME)..."
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$OUT_DIR/$ZIP_NAME"

echo "3/4 Creating drag-and-drop DMG ($DMG_NAME)..."
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP_DIR" "$STAGING/Copycat.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create \
  -volname "Copycat" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$OUT_DIR/$DMG_NAME" >/dev/null

echo "4/4 Writing SHA-256 checksums..."
(cd "$OUT_DIR" && shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt)

echo ""
echo "Release artifacts ready in $OUT_DIR:"
ls -lh "$OUT_DIR"
cat "$OUT_DIR/SHA256SUMS.txt"
