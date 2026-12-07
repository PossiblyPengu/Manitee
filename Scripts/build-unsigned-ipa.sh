#!/usr/bin/env bash
#
# Build an unsigned Manitee IPA for AltStore, SideStore or Sideloadly.
# Run from a Mac with Xcode 26 or later: bash Scripts/build-unsigned-ipa.sh
#

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT/build"
DERIVED="$BUILD_DIR/DerivedData"
IPA="$BUILD_DIR/Manitee.ipa"
PAYLOAD="$BUILD_DIR/Payload"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

xcodebuild \
  -project "$ROOT/Manitee.xcodeproj" \
  -scheme Manitee \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

APP="$DERIVED/Build/Products/Release-iphoneos/Manitee.app"
if [[ ! -d "$APP" ]]; then
  echo "Manitee.app was not produced at $APP" >&2
  exit 1
fi

mkdir -p "$PAYLOAD"
ditto "$APP" "$PAYLOAD/Manitee.app"
(cd "$BUILD_DIR" && /usr/bin/zip -qry "$IPA" Payload)
rm -rf "$PAYLOAD"

echo "Built $IPA"
echo "Use it with AltStore, SideStore or Sideloadly."
