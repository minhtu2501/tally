#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "$0")"

swift --version
xcodebuild -version
swift build
swift test
xcodebuild -project Tally.xcodeproj -scheme Tally -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Tally.xcodeproj -scheme Tally -destination "platform=macOS" CODE_SIGNING_ALLOWED=NO test
