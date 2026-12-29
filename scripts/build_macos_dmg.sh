#!/usr/bin/env bash
#
# build_macos_dmg.sh
# Builds a Universal (Apple Silicon arm64 + Intel x86_64) native macOS .app,
# generates a high-resolution .icns icon, ad-hoc signs the bundle, and packages
# both GalaxyBudsControl-macOS.dmg (drag-to-Applications) and .zip.
#

set -euo pipefail

APP_NAME="GalaxyBudsControl"
DISPLAY_NAME="Galaxy Buds Control"
BUILD_DIR="build/macos"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
DMG_STAGING="${BUILD_DIR}/dmg_root"
DMG_OUTPUT="${BUILD_DIR}/${APP_NAME}-macOS.dmg"
ZIP_OUTPUT="${BUILD_DIR}/${APP_NAME}-macOS.zip"
ICON_SRC="GalaxyBudsControl/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-Light.png"

echo "==> Building Universal macOS binary (arm64 + x86_64)..."
swift build -c release --arch arm64 --arch x86_64 --product "${APP_NAME}"

BIN_PATH=$(swift build -c release --arch arm64 --arch x86_64 --product "${APP_NAME}" --show-bin-path)/${APP_NAME}
echo "==> Built binary at: ${BIN_PATH}"
file "${BIN_PATH}"

echo "==> Assembling ${APP_BUNDLE}..."
rm -rf "${BUILD_DIR}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources"

cp "${BIN_PATH}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
chmod +x "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
cp "macOS/Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
printf "APPL????" > "${APP_BUNDLE}/Contents/PkgInfo"

if [[ -f "${ICON_SRC}" ]]; then
  echo "==> Generating AppIcon.icns..."
  ICONSET_DIR="${BUILD_DIR}/AppIcon.iconset"
  mkdir -p "${ICONSET_DIR}"
  for size in 16 32 128 256 512; do
    sips -z "${size}" "${size}" "${ICON_SRC}" --out "${ICONSET_DIR}/icon_${size}x${size}.png" >/dev/null
    size2x=$((size * 2))
    sips -z "${size2x}" "${size2x}" "${ICON_SRC}" --out "${ICONSET_DIR}/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "${ICONSET_DIR}" -o "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
  rm -rf "${ICONSET_DIR}"
fi

echo "==> Ad-hoc code signing ${APP_BUNDLE}..."
codesign --force --deep --sign - "${APP_BUNDLE}"

echo "==> Creating ${ZIP_OUTPUT}..."
ditto -c -k --sequesterRsrc --keepParent "${APP_BUNDLE}" "${ZIP_OUTPUT}"

echo "==> Creating drag-to-Applications ${DMG_OUTPUT}..."
mkdir -p "${DMG_STAGING}"
cp -R "${APP_BUNDLE}" "${DMG_STAGING}/${DISPLAY_NAME}.app"
ln -s /Applications "${DMG_STAGING}/Applications"

hdiutil create \
  -volname "${DISPLAY_NAME}" \
  -srcfolder "${DMG_STAGING}" \
  -ov \
  -format UDZO \
  "${DMG_OUTPUT}"

rm -rf "${DMG_STAGING}"
ls -lh "${DMG_OUTPUT}" "${ZIP_OUTPUT}"
