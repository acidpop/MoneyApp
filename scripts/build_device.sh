#!/bin/bash
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcodebuild -project MoneyApp.xcodeproj -scheme MoneyApp \
  -configuration Release -destination 'generic/platform=iOS' \
  -sdk iphoneos -derivedDataPath "$work/build" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build

mkdir -p "$work/Payload"
app="$work/Payload/MoneyApp.app"
ditto "$work/build/Build/Products/Release-iphoneos/MoneyApp.app" "$app"
binary="$app/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Info.plist")"
test -x "$binary"
archs=$(xcrun lipo -archs "$binary")
echo "Device architectures: $archs"
[[ " $archs " == *" arm64 "* ]] || { echo "Missing arm64"; exit 1; }
xcrun vtool -show-build "$binary" | tee "$work/platform.txt"
grep -Eiq 'platform[[:space:]]+IOS[[:space:]]*$' "$work/platform.txt"
(cd "$work" && zip -qry MoneyApp-unsigned.ipa Payload)
python3 scripts/verify_ipa.py "$work/MoneyApp-unsigned.ipa"
cp "$work/MoneyApp-unsigned.ipa" .
shasum -a 256 MoneyApp-unsigned.ipa | tee MoneyApp-unsigned.ipa.sha256
