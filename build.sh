#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="$PWD/build/Payload/ThompsonClips.app"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
rm -rf "$PWD/build"
mkdir -p "$APP"
xcrun --sdk iphoneos swiftc -sdk "$SDK" -target arm64-apple-ios16.0 \
  -O -parse-as-library -module-name ThompsonClips -framework SwiftUI -framework SafariServices \
  -framework UIKit App/ThompsonClipsMonitor.swift -o "$APP/ThompsonClips"
cp App/Info.plist "$APP/Info.plist"
python3 App/generate_icons.py "$APP"
printf %s "APPL????" > "$APP/PkgInfo"
plutil -lint "$APP/Info.plist"
file "$APP/ThompsonClips"
xcrun vtool -show-build "$APP/ThompsonClips"
(cd build && zip -q -r ThompsonClips-1.0.0-unsigned.ipa Payload)
unzip -t build/ThompsonClips-1.0.0-unsigned.ipa
shasum -a 256 build/ThompsonClips-1.0.0-unsigned.ipa > build/sha256.txt
