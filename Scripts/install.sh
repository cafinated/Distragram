#!/bin/sh
set -eu
if [ "$#" -ne 1 ]; then
  echo "Usage: Scripts/install.sh DEVICE_IDENTIFIER (see xcrun devicectl list devices)" >&2
  exit 2
fi
cd "$(dirname "$0")/.."
xcodebuild -project Distragram.xcodeproj -scheme Distragram -configuration Release \
  -destination "id=$1" -derivedDataPath .build/phone \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
app=.build/phone/Build/Products/Release-iphoneos/Distragram.app
identifier=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
xcrun devicectl device install app --device "$1" "$app"
xcrun devicectl device process launch --device "$1" "$identifier"
