#!/usr/bin/env bash
set -euo pipefail

# Xcode 26 cannot read project.xcproj. Only convert a temporary copy.
cd "$(dirname "$0")/.."
project=GameHub.xcodeproj
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
git ls-files -z | tar -cf - --null -T - | tar -xf - -C "$temp"
xcodebuild -project "$temp/$project" -convert-project pbxproj

# Xcode 27 writes object version 110. Xcode 26.6 supports version 100.
sed -e 's/objectVersion = 110;/objectVersion = 100;/' \
    -e 's/preferredProjectObjectVersion = 110;/preferredProjectObjectVersion = 100;/' \
    "$temp/$project/project.pbxproj" > "$temp/ci.pbxproj"
plutil -lint "$temp/ci.pbxproj"
cp "$temp/ci.pbxproj" .github/xcode26.pbxproj
shasum -a 256 "$project/project.xcproj" > .github/xcode26.sha256
