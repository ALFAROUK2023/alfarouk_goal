#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${IOS_SIMULATOR_DESTINATION:?Set IOS_SIMULATOR_DESTINATION to platform=iOS Simulator,id=YOUR_DEVICE_UDID}"
mkdir -p .build
xcodebuild -project AlfaroukGoals.xcodeproj -scheme AlfaroukGoals -destination "$IOS_SIMULATOR_DESTINATION" -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual CODE_SIGN_ENTITLEMENTS=AlfaroukGoals/Simulator.entitlements build-for-testing 2>&1 | tee .build/xcodebuild.log
APP=.build/DerivedData/Build/Products/Debug-iphonesimulator/AlfaroukGoals.app
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")" = com.alfarouk.goals.ios
test -f "$APP/AlfaroukGoals"
test ! -d "$APP/Resources"
SIMULATOR_ID="${IOS_SIMULATOR_DESTINATION##*id=}"
xcrun simctl boot "$SIMULATOR_ID" || true
xcrun simctl bootstatus "$SIMULATOR_ID" -b
xcrun simctl install "$SIMULATOR_ID" "$APP"
xcodebuild -project AlfaroukGoals.xcodeproj -scheme AlfaroukGoals -destination "$IOS_SIMULATOR_DESTINATION" -parallel-testing-enabled NO -derivedDataPath .build/DerivedData -resultBundlePath .build/TestResults.xcresult CODE_SIGNING_ALLOWED=NO test-without-building 2>&1 | tee -a .build/xcodebuild.log
