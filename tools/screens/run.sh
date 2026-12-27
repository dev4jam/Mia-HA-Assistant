#!/bin/sh
# Screenshots of the app in every pose, from the simulator build in build/. Result: build/shots/<tag>-<pose>-<sample>.png
# Usage: tools/screens/run.sh tag simulator-id poses samples ["launch arguments"]
# Poses: closed|open|half (iPhone Duo) or flat, then -portrait or -landscape. Example: closed-portrait,half-landscape
cd "$(dirname "$0")/../.." || exit 1
. ./.env
D=build/screens
mkdir -p build/shots build/log
[ $D/built -nt tools/screens/Walk/Walk.swift ] || {
  mkdir -p $D && cp -R tools/screens/Host tools/screens/Walk tools/screens/project.yml $D && (cd $D && xcodegen generate --quiet)
  xcodebuild build-for-testing -project $D/Screens.xcodeproj -scheme Walk -destination "generic/platform=iOS Simulator" \
    -derivedDataPath $D/dd > build/log/screens-build.txt 2>&1 || { grep "error:" build/log/screens-build.txt; exit 1; }
  touch $D/built
}
xcrun simctl bootstatus "$2" -b > /dev/null
xcrun simctl install "$2" build/Build/Products/Debug-iphonesimulator/Mia.app
xcrun simctl privacy "$2" grant microphone "$MIA_BUNDLE_ID"
export TEST_RUNNER_OUT="$PWD/build/shots" TEST_RUNNER_TAG="$1" TEST_RUNNER_BUNDLE="$MIA_BUNDLE_ID"
export TEST_RUNNER_POSES="$3" TEST_RUNNER_SAMPLES="$4" TEST_RUNNER_ARGS="$5"
xcodebuild test-without-building -project $D/Screens.xcodeproj -scheme Walk -destination "id=$2" \
  -derivedDataPath $D/dd > "build/log/screens-$1.txt" 2>&1 || grep "error" "build/log/screens-$1.txt" | head -5
