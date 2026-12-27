#!/bin/sh
# Builds the voice library for the iPhone and the simulator into build/MiaVoice.xcframework.
# Fetches the pinned Pokka source on the first run. Needs Rust with both iOS targets.
set -e
cd "$(dirname "$0")"
COMMIT=e4841cba05cadd6a29237f06257d49d45ccaf238
SOURCE=../build/pokka-src
export PATH="$HOME/.cargo/bin:$PATH" CARGO_TARGET_DIR=../build/voice IPHONEOS_DEPLOYMENT_TARGET=26.0

if [ ! -d "$SOURCE" ]; then
  git init -q "$SOURCE"
  git -C "$SOURCE" fetch -q --depth 1 https://github.com/bgub/pokka.git "$COMMIT"
  git -C "$SOURCE" checkout -q FETCH_HEAD
  git -C "$SOURCE" apply "$PWD/pokka-ios.patch"
fi

cargo build --release --lib --target aarch64-apple-ios
cargo build --release --lib --target aarch64-apple-ios-sim
rm -rf ../build/MiaVoice.xcframework
xcodebuild -create-xcframework \
  -library ../build/voice/aarch64-apple-ios/release/libmia_voice.a -headers include \
  -library ../build/voice/aarch64-apple-ios-sim/release/libmia_voice.a -headers include \
  -output ../build/MiaVoice.xcframework
