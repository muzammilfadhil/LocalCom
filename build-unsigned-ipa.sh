#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v xcodebuild >/dev/null; then
  echo "Requires macOS with full Xcode installed and configured." >&2; exit 1
fi
mkdir -p dist
xcodebuild -project LocalCom.xcodeproj -scheme LocalCom -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$PWD/.build/ios" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
rm -rf .build/Payload
mkdir -p .build/Payload
cp -R .build/ios/Build/Products/Release-iphoneos/LocalCom.app .build/Payload/
rm -f dist/LocalCom-unsigned.ipa
(cd .build && zip -qr ../dist/LocalCom-unsigned.ipa Payload)
echo "Unsigned IPA: dist/LocalCom-unsigned.ipa (must be signed before installation)"
