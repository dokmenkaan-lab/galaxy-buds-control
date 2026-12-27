#!/usr/bin/env bash
#
# build_ipa.sh
# Builds an unsigned iOS .ipa archive of Galaxy Buds Control compatible with
# AltStore, SideStore, Feather, and Sideloadly (no paid Apple Developer account required).
#
# Requirements: macOS with Xcode 16+ (Swift 6) installed.
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILD_DIR="${PROJECT_ROOT}/build"
ARCHIVE_PATH="${BUILD_DIR}/GalaxyBudsControl.xcarchive"
PAYLOAD_DIR="${BUILD_DIR}/Payload"
OUTPUT_IPA="${BUILD_DIR}/GalaxyBudsControl.ipa"

echo "==> Cleaning previous build output..."
rm -rf "${BUILD_DIR}"
mkdir -p "${PAYLOAD_DIR}"

echo "==> Building unsigned Release archive (iphoneos / arm64)..."
xcodebuild \
  -project "${PROJECT_ROOT}/GalaxyBudsControl.xcodeproj" \
  -scheme "GalaxyBudsControl" \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -archivePath "${ARCHIVE_PATH}" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  AD_HOC_CODE_SIGNING_ALLOWED=NO \
  archive

APP_BUNDLE="${ARCHIVE_PATH}/Products/Applications/GalaxyBudsControl.app"
if [[ ! -d "${APP_BUNDLE}" ]]; then
  echo "Error: Expected .app bundle not found at ${APP_BUNDLE}" >&2
  exit 1
fi

echo "==> Packaging Payload into GalaxyBudsControl.ipa..."
cp -R "${APP_BUNDLE}" "${PAYLOAD_DIR}/"
(
  cd "${BUILD_DIR}"
  zip -qry "${OUTPUT_IPA}" Payload
)

rm -rf "${PAYLOAD_DIR}"

echo ""
echo "Success: Unsigned IPA built at:"
echo "  ${OUTPUT_IPA}"
echo ""
echo "Install using AltStore, SideStore, Feather, or Sideloadly."
