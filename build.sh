#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="OpenClaw Doctor"
BUNDLE_ID="com.openclaw.doctor"
BUILD_DIR="${PROJECT_DIR}/.build/release"
APP_DIR="${PROJECT_DIR}/dist/${APP_NAME}.app"
DMG_DIR="${PROJECT_DIR}/dist"
DMG_NAME="OpenClawDoctor-1.0.0.dmg"

echo "=== Building OpenClaw Doctor ==="

# 0. Generate app icon
echo "[0/5] Generating app icon..."
ICON_SCRIPT="${PROJECT_DIR}/scripts/generate-icon.swift"
ICONSET_PATH="/tmp/AppIcon.iconset"
ICNS_PATH="${PROJECT_DIR}/Sources/OpenClawDoctor/Resources/AppIcon.icns"

swift "$ICON_SCRIPT" 2>&1
if [ -d "$ICONSET_PATH" ]; then
    iconutil -c icns "$ICONSET_PATH" -o "$ICNS_PATH" 2>&1
    echo "  Icon: $ICNS_PATH"
else
    echo "  Warning: Icon generation failed, skipping"
fi

# 1. Build release binary
echo "[1/5] Compiling release build..."
cd "$PROJECT_DIR"
swift build -c release 2>&1

BINARY="${BUILD_DIR}/OpenClawDoctor"
if [ ! -f "$BINARY" ]; then
    echo "ERROR: Binary not found at $BINARY"
    exit 1
fi
echo "  Binary: $BINARY ($(du -h "$BINARY" | cut -f1))"

# 2. Create .app bundle
echo "[2/5] Creating .app bundle..."
rm -rf "$APP_DIR"
mkdir -p "${APP_DIR}/Contents/MacOS"
mkdir -p "${APP_DIR}/Contents/Resources"

# Copy binary
cp "$BINARY" "${APP_DIR}/Contents/MacOS/OpenClawDoctor"

# Copy Info.plist
cp "${PROJECT_DIR}/Sources/OpenClawDoctor/Resources/Info.plist" "${APP_DIR}/Contents/"

# Copy icon if it exists
if [ -f "$ICNS_PATH" ]; then
    cp "$ICNS_PATH" "${APP_DIR}/Contents/Resources/AppIcon.icns"
fi

# Create PkgInfo
echo -n "APPL????" > "${APP_DIR}/Contents/PkgInfo"

# Sign the app (ad-hoc for local use)
echo "[3/5] Signing app..."
codesign --force --deep --sign - "${APP_DIR}" 2>/dev/null || echo "  Warning: codesign not available, skipping"

echo "  App bundle: ${APP_DIR}"
echo "  Size: $(du -sh "$APP_DIR" | cut -f1)"

# 3. Create DMG
echo "[4/5] Creating DMG..."
rm -f "${DMG_DIR}/${DMG_NAME}"

# Create temporary DMG directory
STAGING="${DMG_DIR}/dmg-staging"
rm -rf "$STAGING"
mkdir -p "$STAGING"
cp -R "$APP_DIR" "$STAGING/"

# Create symlink to /Applications
ln -s /Applications "$STAGING/Applications"

# Create DMG
hdiutil create \
    -volname "OpenClaw Doctor" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    "${DMG_DIR}/${DMG_NAME}" 2>/dev/null

rm -rf "$STAGING"

echo ""
echo "=== Build Complete ==="
echo "  App:  ${APP_DIR}"
echo "  DMG:  ${DMG_DIR}/${DMG_NAME}"
echo ""
echo "To install:"
echo "  1. Open ${DMG_DIR}/${DMG_NAME}"
echo "  2. Drag 'OpenClaw Doctor' to Applications"
echo "  3. Launch from Applications or Spotlight"
echo ""
echo "Or run directly:"
echo "  open '${APP_DIR}'"
