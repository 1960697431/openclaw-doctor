#!/bin/bash
set -e
cd "$(dirname "$0")"

APP_NAME="OpenClaw Doctor"
BUNDLE_DIR="dist/${APP_NAME}.app"
DMG_NAME="dist/OpenClawDoctor-1.0.1.dmg"
BINARY=".build/release/OpenClawDoctor"
RESOURCES_SRC="Sources/OpenClawDoctor/Resources"

echo "→ Preparing app bundle..."
mkdir -p "${BUNDLE_DIR}/Contents/MacOS"
mkdir -p "${BUNDLE_DIR}/Contents/Resources"

# Copy binary
cp "${BINARY}" "${BUNDLE_DIR}/Contents/MacOS/OpenClawDoctor"

# Copy resources
cp "${RESOURCES_SRC}/Info.plist" "${BUNDLE_DIR}/Contents/Info.plist"
cp "${RESOURCES_SRC}/AppIcon.icns" "${BUNDLE_DIR}/Contents/Resources/AppIcon.icns"

# PkgInfo
echo -n "APPL????" > "${BUNDLE_DIR}/Contents/PkgInfo"

# Ad-hoc code sign
codesign --force --deep --sign - "${BUNDLE_DIR}" 2>/dev/null || true

echo "→ Creating DMG..."
rm -f "${DMG_NAME}"
hdiutil create -volname "${APP_NAME}" \
  -srcfolder "${BUNDLE_DIR}" \
  -ov -format UDZO \
  "${DMG_NAME}"

echo "→ Done! App: ${BUNDLE_DIR}"
echo "→ Done! DMG: ${DMG_NAME}"
