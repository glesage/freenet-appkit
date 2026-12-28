#!/usr/bin/env bash
# Build the iOS demo app for the simulator (default) or a device.
#   harness/build-ios-app.sh [Debug|Release] [simulator|device]
# Device builds need a signing team: DEVELOPMENT_TEAM=<team id>. Simulator
# builds are arm64 only (Apple silicon Macs), matching the XCFramework.
set -euo pipefail
cd "$(dirname "$0")/.."
config="${1:-Release}"
kind="${2:-simulator}"
if [ "$kind" = "device" ]; then
  : "${DEVELOPMENT_TEAM:?set DEVELOPMENT_TEAM to your Apple team ID}"
  destination="generic/platform=iOS"
  if [ -n "${DEVICE_ID:-}" ]; then destination="id=$DEVICE_ID"; fi
  xcodebuild -quiet -project ios/AppKitDemo.xcodeproj -scheme AppKitDemo -configuration "$config" \
    -sdk iphoneos -destination "$destination" -derivedDataPath build/ios/DerivedData \
    DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" -allowProvisioningUpdates build
else
  # Signed to run locally: the Keychain refuses an unsigned app.
  xcodebuild -quiet -project ios/AppKitDemo.xcodeproj -scheme AppKitDemo -configuration "$config" \
    -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build/ios/DerivedData \
    CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual build
fi
