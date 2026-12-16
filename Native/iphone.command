#!/bin/zsh
set -eu
cd "${0:A:h}"
./prepare.zsh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
id=${IPHONE_ID:-1C506324-CB29-4C4C-BB4A-F71F4569AAF9}
xcrun simctl bootstatus "$id" -b
open "devices://device/open?id=$id"
xcodebuild -quiet -project iOS/Hafi.xcodeproj -scheme Hafi -configuration Debug -sdk iphonesimulator -destination "platform=iOS Simulator,id=$id" -derivedDataPath .build/ios build
xcrun simctl install "$id" .build/ios/Build/Products/Debug-iphonesimulator/Hafi.app
xcrun simctl launch --terminate-running-process "$id" bi.hafi.nativepreview
