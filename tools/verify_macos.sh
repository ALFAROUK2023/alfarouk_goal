#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${IOS_SIMULATOR_DESTINATION:?Set IOS_SIMULATOR_DESTINATION to platform=iOS Simulator,id=YOUR_DEVICE_UDID}"
mkdir -p .build
xcodebuild -project AlfaroukGoals.xcodeproj -scheme AlfaroukGoals -destination "$IOS_SIMULATOR_DESTINATION" -resultBundlePath .build/TestResults.xcresult CODE_SIGNING_ALLOWED=NO test 2>&1 | tee .build/xcodebuild.log
