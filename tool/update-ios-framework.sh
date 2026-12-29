#!/usr/bin/env bash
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
find "$FW" \( -name '*.abi.json' -o -name '*.swiftsourceinfo' \) -delete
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
