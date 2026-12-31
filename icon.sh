#!/bin/sh
# Draws the app icon, light and dark, with the dial of the app itself. Usage: ./icon.sh [simulator name]
cd "$(dirname "$0")" || exit 1
phone=${1:-iPhone 18 Pro}
icons=Mia/Resources/Assets.xcassets/AppIcon.appiconset
./generate.sh || exit 1
xcodebuild -project Mia.xcodeproj -scheme Mia -destination "platform=iOS Simulator,name=$phone" \
  -derivedDataPath build/icon build > build/icon.log 2>&1 || { grep "error:" build/icon.log | sort -u; exit 1; }
xcrun simctl boot "$phone" 2> /dev/null
xcrun simctl bootstatus "$phone" > /dev/null
app=build/icon/Build/Products/Debug-iphonesimulator/Mia.app
id=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$app/Info.plist")
xcrun simctl install "$phone" "$app"
for look in light dark; do
  xcrun simctl ui "$phone" appearance $look
  xcrun simctl launch --terminate-running-process "$phone" "$id" -sample icon > /dev/null
  sleep 4
  xcrun simctl io "$phone" screenshot "build/icon-$look.png" 2> /dev/null
  # The picture stands in the middle of the screen, 1024 pixels wide. By way of JPEG it loses its transparency,
  # which an icon must not have.
  sips -s format jpeg -s formatOptions best -c 1024 1024 "build/icon-$look.png" --out "build/icon-$look.jpg" > /dev/null
  sips -s format png "build/icon-$look.jpg" --out "$icons/$look.png" > /dev/null
done
xcrun simctl ui "$phone" appearance light
