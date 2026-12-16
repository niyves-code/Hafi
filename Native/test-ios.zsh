#!/bin/zsh
set -eu
cd "${0:A:h}"
./prepare.zsh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
id=${IPHONE_ID:-1C506324-CB29-4C4C-BB4A-F71F4569AAF9}
xcodebuild -project iOS/Hafi.xcodeproj -scheme Hafi -sdk iphonesimulator -destination "platform=iOS Simulator,id=$id" -derivedDataPath .build/ios -parallel-testing-enabled NO test > .build/ui.log 2>&1 || { tail -20 .build/ui.log; exit 1; }
tail -10 .build/ui.log
