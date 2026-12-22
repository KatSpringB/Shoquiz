#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
ARCHIVE="$PROJECT_DIR/Shoquiz NiOS.xcarchive"

while true; do
  read -r -p "Build for SideStore or App Store? [s/a]: " BUILD_CHOICE
  BUILD_CHOICE="$(printf '%s' "$BUILD_CHOICE" | tr '[:upper:]' '[:lower:]')"
  case "$BUILD_CHOICE" in
    s|side|sidestore)
      BUILD_MODE="sidestore"
      ENTITLEMENTS_FILE="Shoquiz NiOS/Shoquiz NiOS SideStore.entitlements"
      PREPROCESSOR_DEFINITIONS="SHOQUIZ_SIDESTORE=1"
      PACKAGE_EXTENSION="tipa"
      break
      ;;
    a|app|appstore|app-store)
      BUILD_MODE="appstore"
      ENTITLEMENTS_FILE="Shoquiz NiOS/Shoquiz NiOS.entitlements"
      PREPROCESSOR_DEFINITIONS=""
      PACKAGE_EXTENSION="ipa"
      break
      ;;
    *)
      echo "Enter s for SideStore or a for App Store."
      ;;
  esac
done

PACKAGE="$PROJECT_DIR/Shoquiz NiOS.$PACKAGE_EXTENSION"

xcodebuild archive \
  -project "$PROJECT_DIR/Shoquiz NiOS.xcodeproj" \
  -scheme "Shoquiz" \
  -archivePath "$ARCHIVE" \
  -configuration Release \
  SHOQUIZ_BUILD_MODE="$BUILD_MODE" \
  INFOPLIST_KEY_ShoquizBuildMode="$BUILD_MODE" \
  INFOPLIST_PREPROCESSOR_DEFINITIONS="$PREPROCESSOR_DEFINITIONS" \
  SHOQUIZ_ENTITLEMENTS_FILE="$ENTITLEMENTS_FILE" \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO && \
if [ "$(/usr/libexec/PlistBuddy -c 'Print :ShoquizBuildMode' "$ARCHIVE/Products/Applications/Shoquiz.app/Info.plist")" != "$BUILD_MODE" ]; then
  echo "Error: archived app is missing the selected build mode ($BUILD_MODE)." >&2
  exit 1
fi && \
rm -rf "$PROJECT_DIR/Payload" \
       "$PROJECT_DIR/Shoquiz NiOS.ipa" \
       "$PROJECT_DIR/Shoquiz NiOS.tipa" && \
mkdir -p "$PROJECT_DIR/Payload" && \
cp -R "$ARCHIVE/Products/Applications/Shoquiz.app" \
      "$PROJECT_DIR/Payload/" && \
cd "$PROJECT_DIR" && \
ditto -c -k --sequesterRsrc --keepParent \
  "Payload" \
  "${PACKAGE##*/}" && \
rm -rf "Payload"
