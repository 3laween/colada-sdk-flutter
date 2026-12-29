#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

FW_DIR="ios/Frameworks/Colada.xcframework"
PODSPEC="ios/colada_sdk.podspec"
MANIFEST="ios/colada_sdk/Package.swift"

fail() { echo "::error::$*" >&2; exit 1; }

pin="$(sed -n -E 's#.*\.package\(url: "https://github.com/3laween/colada-sdk-ios.git", exact: "([0-9.]+)"\).*#\1#p' "$MANIFEST")"
[[ -n "$pin" ]] || fail "$MANIFEST has no exact pin on colada-sdk-ios."

grep -q "vendored_frameworks *= *'Frameworks/Colada.xcframework'" "$PODSPEC" \
  || fail "$PODSPEC does not vendor Frameworks/Colada.xcframework."
if grep -qE "^[[:space:]]*s\.dependency +'Colada'" "$PODSPEC"; then
  fail "$PODSPEC still depends on the 'Colada' pod. CocoaPods Trunk is read-only, so it must vendor the bundled framework instead."
fi

[[ -f "$FW_DIR/Info.plist" ]] || fail "$FW_DIR is missing. Run tool/update-ios-framework.sh $pin."

for slice in ios-arm64 ios-arm64_x86_64-simulator; do
  fw="$FW_DIR/$slice/Colada.framework"
  [[ -f "$fw/Colada" ]] || fail "$fw/Colada is missing."
  [[ -f "$fw/PrivacyInfo.xcprivacy" ]] || fail "$fw/PrivacyInfo.xcprivacy is missing."
  version="$(grep -A1 '<key>CFBundleShortVersionString</key>' "$fw/Info.plist" \
    | sed -n -E 's#.*<string>([^<]+)</string>.*#\1#p')"
  [[ "$version" == "$pin" ]] \
    || fail "Bundled $slice framework is $version, but $MANIFEST pins $pin. Run tool/update-ios-framework.sh $pin."
done

filetype="$(od -An -tx1 -j12 -N1 "$FW_DIR/ios-arm64/Colada.framework/Colada" | tr -d ' ')"
[[ "$filetype" == "06" ]] || fail "Bundled device framework is not a dynamic library (Mach-O filetype $filetype)."

echo "Bundled iOS SDK and Swift Package Manager pin are both $pin."
