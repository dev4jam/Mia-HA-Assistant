#!/bin/sh
# Builds, installs and starts the app on the iPhone from .env. Usage: ./device.sh [launch arguments]
cd "$(dirname "$0")" || exit 1
[ -f .env ] || { echo "Copy .env.example to .env and fill it in"; exit 1; }
. ./.env
[ -n "$MIA_TEAM_ID" ] && [ -n "$MIA_BUNDLE_ID" ] && [ -n "$MIA_DEVICE_ID" ] ||
  { echo "Set MIA_TEAM_ID, MIA_BUNDLE_ID and MIA_DEVICE_ID in .env"; exit 1; }
./generate.sh || exit 1
xcodebuild -project Mia.xcodeproj -scheme Mia -destination "platform=iOS,id=$MIA_DEVICE_ID" \
  -derivedDataPath build/device -allowProvisioningUpdates build > build/device.log 2>&1 ||
  { grep "error:" build/device.log | sort -u; exit 1; }
xcrun devicectl device install app --device "$MIA_DEVICE_ID" build/device/Build/Products/Debug-iphoneos/Mia.app |
  grep -iE "installed|error"
# A debug build connects to Home Assistant with these once and keeps the token in the phone's Keychain.
export DEVICECTL_CHILD_MIA_HOME_URL="$MIA_HOME_URL" DEVICECTL_CHILD_MIA_HOME_TOKEN="$MIA_HOME_TOKEN"
xcrun devicectl device process launch --terminate-existing --device "$MIA_DEVICE_ID" "$MIA_BUNDLE_ID" -- "$@" | tail -1
