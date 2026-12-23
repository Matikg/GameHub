#!/usr/bin/env bash
set -euo pipefail

platform=$1
case "$platform" in
  iOS) prefix="iPhone" ;;
  tvOS) prefix="Apple TV" ;;
  *) echo "Usage: $0 iOS|tvOS" >&2; exit 2 ;;
esac

# Installed simulator runtimes can lag behind the Xcode SDK.
device_id=$(xcrun simctl list devices available --json |
  jq -er --arg platform "$platform" --arg prefix "$prefix" '
    [.devices | to_entries[]
      | select(.key | contains("SimRuntime.\($platform)-27-"))
      | (.key | split("-")[2] | tonumber) as $minor
      | .value[] | select(.isAvailable and (.name | startswith($prefix)))
      | {minor: $minor, udid: .udid}]
    | max_by(.minor).udid // error("No available \($platform) 27 simulator")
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
