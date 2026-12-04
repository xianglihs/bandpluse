#!/bin/bash
# 有 Mac 的话，一条命令出 ipa（不签名版，回头用 Sideloadly 签）
set -e
cd "$(dirname "$0")/.."

xcodebuild \
  -project BandPulse.xcodeproj \
  -scheme BandPulse \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

rm -rf Payload BandPulse-unsigned.ipa
mkdir -p Payload
cp -R build/Build/Products/Release-iphoneos/BandPulse.app Payload/
zip -qry BandPulse-unsigned.ipa Payload
rm -rf Payload

echo "✅ 出好了：$(pwd)/BandPulse-unsigned.ipa"
