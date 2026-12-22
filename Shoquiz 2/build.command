#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
ARCHIVE="$PROJECT_DIR/Shoquiz 2.xcarchive"

if [[ ! -f "$PROJECT_DIR/litehook/src/litehook.h" ]]; then
  git -C "$PROJECT_DIR" submodule update --init --recursive
fi

xcodebuild archive \
  -project "$PROJECT_DIR/LiveContainer.xcodeproj" \
  -scheme "LiveContainer" \
  -archivePath "$ARCHIVE" \
  -sdk iphoneos \
  -arch arm64 \
  -configuration Release \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO && \
rm -rf "$PROJECT_DIR/Payload" \
       "$PROJECT_DIR/Shoquiz 2.ipa" \
       "$PROJECT_DIR/Shoquiz 2.tipa" && \
mkdir -p "$PROJECT_DIR/Payload" && \
cp -R "$ARCHIVE/Products/Applications/LiveContainer.app" \
      "$PROJECT_DIR/Payload/" && \
cd "$PROJECT_DIR" && \
ditto -c -k --sequesterRsrc --keepParent \
  "Payload" \
  "Shoquiz 2.ipa" && \
cp "Shoquiz 2.ipa" "Shoquiz 2.tipa" && \
rm -rf "Payload"
