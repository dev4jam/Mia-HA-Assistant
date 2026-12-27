#!/bin/sh
# Builds the app and runs every test on the simulator. Usage: ./test.sh [simulator name]
cd "$(dirname "$0")" || exit 1
./generate.sh || exit 1
tools/lint_strings.py || exit 1
xcodebuild -project Mia.xcodeproj -scheme Mia -destination "platform=iOS Simulator,name=${1:-iPhone 18 Pro}" \
  -derivedDataPath build test > build/test.log 2>&1
code=$?
grep -E "error: [^→]*$|warning: |✘ |Test run with|\*\* TEST" build/test.log | grep -vE "appintents|Test case|started\.$" | sort -u
exit $code
