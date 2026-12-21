#!/usr/bin/env bash
# Global check: the app builds for the iOS Simulator (macOS + Xcode 26).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
command -v xcodebuild >/dev/null || { echo "xcodebuild not found: the build check runs on macOS with Xcode 26."; exit 2; }
xcodebuild build -project ios-frisfocus/FrisFocus.xcodeproj -scheme "${SCHEME:-FrisFocus}" \
  -destination "generic/platform=iOS Simulator" -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO -quiet
