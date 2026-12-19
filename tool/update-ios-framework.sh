#!/usr/bin/env bash
#
# update-ios-framework.sh <version>
#
# Replaces the native Colada iOS SDK bundled at ios/Frameworks/Colada.xcframework
# with the published release <version> (for example 0.3.1), and pins
# ios/colada_sdk/Package.swift to the same version.
#
# Why the binary is bundled: CocoaPods Trunk has been read-only since
# 2 December 2026, so no Colada version after 0.3.0 can be published there. Apps
# that resolve this plugin through CocoaPods get the SDK from this bundled copy
# instead (colada_sdk.podspec vendors it). Apps that use Swift Package Manager
# still get it from the public binary package, github.com/3laween/colada-sdk-ios,
# at the version Package.swift pins. Both must be the same release:
# tool/check-ios-framework.sh enforces that in CI.
#
# The download is checked against the checksum in the public package's own
# Package.swift at the release tag, the value Swift Package Manager itself trusts.
# Debug symbols (dSYMs) are dropped to keep the pub package small; they stay in
# the GitHub release. So are the API-digester and source-location files, which
# apps never read.
set -euo pipefail

if [[ $# -ne 1 || ! "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "usage: $0 <version>   e.g. $0 0.3.1" >&2
  exit 64
fi
VERSION="$1"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PUBLIC="https://github.com/3laween/colada-sdk-ios"
ZIP_URL="$PUBLIC/releases/download/v$VERSION/Colada.xcframework.zip"
MANIFEST_URL="https://raw.githubusercontent.com/3laween/colada-sdk-ios/v$VERSION/Package.swift"
DEST="ios/Frameworks/Colada.xcframework"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "==> Reading the checksum for $VERSION from the public Package.swift"
expected="$(curl -fsSL "$MANIFEST_URL" | sed -n -E 's/.*checksum: *"([0-9a-f]{64})".*/\1/p')"
[[ -n "$expected" ]] || { echo "ERROR: no checksum in $MANIFEST_URL" >&2; exit 1; }
curl -fsSL "$MANIFEST_URL" | grep -q "releases/download/v$VERSION/Colada.xcframework.zip" \
  || { echo "ERROR: $MANIFEST_URL does not point at the v$VERSION release" >&2; exit 1; }

echo "==> Downloading $ZIP_URL"
curl -fsSL -o "$WORK/Colada.xcframework.zip" "$ZIP_URL"
actual="$(shasum -a 256 "$WORK/Colada.xcframework.zip" | awk '{print $1}')"
[[ "$actual" == "$expected" ]] \
  || { echo "ERROR: checksum $actual does not match $expected" >&2; exit 1; }

unzip -q "$WORK/Colada.xcframework.zip" -d "$WORK"
FW="$WORK/Colada.xcframework"
find "$FW" -type d -name dSYMs -prune -exec rm -rf {} +
# Apps never read these: .abi.json feeds Apple's API digester and .swiftsourceinfo
# maps symbols back to source files. Both carry the build machine's source paths.
find "$FW" \( -name '*.abi.json' -o -name '*.swiftsourceinfo' \) -delete
# Keep the top-level xcframework Info.plist in step with the removed dSYMs.
sed -i '' '/<key>DebugSymbolsPath<\/key>/{N;d;}' "$FW/Info.plist"
plutil -lint -s "$FW/Info.plist"

rm -rf "$DEST"
mkdir -p "$(dirname "$DEST")"
mv "$FW" "$DEST"

echo "==> Pinning ios/colada_sdk/Package.swift to $VERSION"
sed -i '' -E \
  "s#(\.package\(url: \"https://github.com/3laween/colada-sdk-ios.git\", exact: )\"[0-9.]+\"#\1\"$VERSION\"#" \
  ios/colada_sdk/Package.swift

"$ROOT/tool/check-ios-framework.sh"
