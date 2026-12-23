#!/usr/bin/env bash
set -euo pipefail

platform=$1
case "$platform" in
  iOS) prefix="iPhone"; sdk=iphonesimulator ;;
  tvOS) prefix="Apple TV"; sdk=appletvsimulator ;;
  *) echo "Usage: $0 iOS|tvOS" >&2; exit 2 ;;
esac

# Installed simulator runtimes can lag behind the Xcode SDK.
sdk_version=$(xcrun --sdk "$sdk" --show-sdk-version)
device_id=$(xcrun simctl list devices available --json |
  jq -er --arg platform "$platform" --arg prefix "$prefix" --arg major "${sdk_version%%.*}" '
    [.devices | to_entries[]
      | select(.key | contains("SimRuntime.\($platform)-\($major)-"))
      | (.key | split("-")[2] | tonumber) as $minor
      | .value[] | select(.isAvailable and (.name | startswith($prefix)))
      | {minor: $minor, udid: .udid}]
    | max_by(.minor).udid // error("No available \($platform) \($major) simulator")
  ')

results=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/GameHub.XXXXXXXX")
xcodebuild test \
  -project GameHub.xcodeproj \
  -scheme "GameHub $platform" \
  -destination "platform=$platform Simulator,id=$device_id" \
  -resultBundlePath "$results/TestResults-$platform.xcresult" \
  -onlyUsePackageVersionsFromResolvedFile \
  -skipPackagePluginValidation \
  -parallel-testing-enabled NO
