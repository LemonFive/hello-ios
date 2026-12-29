#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ ! -d "ios" ]]; then
  echo "Error: ios/ directory not found. Run 'npx expo prebuild --platform ios --no-install' first." >&2
  exit 1
fi

# Pin the Node binary path for Xcode's React Native bundling script phase
NODE_PATH="$(command -v node)"
echo "export NODE_BINARY=${NODE_PATH}" > ios/.xcode.env.local
echo "Configured ios/.xcode.env.local -> ${NODE_PATH}"

xcodebuild -version

WORKSPACE="$(find ios -maxdepth 1 -name "*.xcworkspace" | head -n 1)"
if [[ -z "$WORKSPACE" ]]; then
  echo "Error: No .xcworkspace found in ios/" >&2
  exit 1
fi

SCHEME="$(basename "$WORKSPACE" .xcworkspace)"
OUTPUT_DIR="${OUTPUT_DIR:-build/ios/ipa}"
LOG_DIR="${LOG_DIR:-build/ios/logs}"
ARCHIVE_PATH="${ARCHIVE_PATH:-build/ios/archive/${SCHEME}.xcarchive}"
STAGING_DIR="build/ios/ipa_staging"
LOG_FILE="${LOG_DIR}/xcodebuild.log"

rm -rf "$ARCHIVE_PATH" "$STAGING_DIR" "$OUTPUT_DIR"
mkdir -p "$OUTPUT_DIR" "$LOG_DIR" "$(dirname "$ARCHIVE_PATH")"

echo "Archiving workspace: ${WORKSPACE} (scheme: ${SCHEME}, configuration: Release, unsigned arm64)"

XCODEBUILD_ARGS=(
  -workspace "$WORKSPACE"
  -scheme "$SCHEME"
  -configuration Release
  -sdk iphoneos
  -destination "generic/platform=iOS"
  -archivePath "$ARCHIVE_PATH"
  CODE_SIGNING_ALLOWED=NO
  CODE_SIGNING_REQUIRED=NO
  CODE_SIGN_IDENTITY=""
  EXPANDED_CODE_SIGN_IDENTITY=""
  DEVELOPMENT_TEAM=""
  archive
)

if command -v xcbeautify >/dev/null 2>&1; then
  xcodebuild "${XCODEBUILD_ARGS[@]}" 2>&1 | tee "$LOG_FILE" | xcbeautify
else
  xcodebuild "${XCODEBUILD_ARGS[@]}" 2>&1 | tee "$LOG_FILE"
fi

APP_PATH="$(find "${ARCHIVE_PATH}/Products/Applications" -maxdepth 1 -name "*.app" | head -n 1)"
if [[ -z "$APP_PATH" ]]; then
  echo "Error: Built .app bundle not found in ${ARCHIVE_PATH}/Products/Applications" >&2
  exit 1
fi

echo "Found archived app bundle: ${APP_PATH}"
ls -la "$APP_PATH"

if [[ ! -f "${APP_PATH}/main.jsbundle" ]]; then
  echo "Error: main.jsbundle not found in ${APP_PATH} (Release JS bundle missing)" >&2
  exit 1
fi

APP_NAME="$(basename "$APP_PATH" .app)"
IPA_PATH="${ROOT_DIR}/${OUTPUT_DIR}/${APP_NAME}-unsigned.ipa"

mkdir -p "${STAGING_DIR}/Payload"
ditto "$APP_PATH" "${STAGING_DIR}/Payload/${APP_NAME}.app"
(cd "$STAGING_DIR" && zip -qr -y "$IPA_PATH" Payload)

rm -rf "$STAGING_DIR"
echo "Successfully generated unsigned IPA:"
ls -lh "$IPA_PATH"
