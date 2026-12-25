#!/bin/bash
# 本地打包 KugouIOS（不需要 GitHub Actions，不需要签名证书）
# 用法: ./build_local.sh          编译 + 打未签名 ipa
#       ./build_local.sh --sim    只编译模拟器版本（Debug，用于跑界面）
set -euo pipefail
cd "$(dirname "$0")"

if [[ "${1:-}" == "--sim" ]]; then
  python3 tools/gen_pbxproj.py >/dev/null
  xcodebuild -project KugouIOS.xcodeproj -target KugouIOS -sdk iphonesimulator \
    -configuration Debug SYMROOT="$PWD/build" CODE_SIGNING_ALLOWED=NO \
    build | tail -5
  echo "模拟器产物: $PWD/build/Debug-iphonesimulator/KugouIOS.app"
  exit 0
fi

echo "== 1/3 重新生成 xcodeproj（新增 Swift 文件后必须跑）=="
python3 tools/gen_pbxproj.py

echo "== 2/3 编译 Release（未签名）=="
xcodebuild -project KugouIOS.xcodeproj -target KugouIOS -sdk iphoneos \
  -configuration Release SYMROOT="$PWD/build" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build 2>&1 | tee build.log | grep -E "error:|BUILD SUCCEEDED|BUILD FAILED" | tail -5

if ! grep -q "BUILD SUCCEEDED" build.log; then
  echo "编译失败，看 build.log 里的 error:"
  exit 1
fi

echo "== 3/3 打包 ipa =="
rm -rf out
mkdir -p out/Payload
cp -R build/Release-iphoneos/KugouIOS.app out/Payload/
(cd out && zip -qry KugouIOS-unsigned.ipa Payload)
ls -lh out/KugouIOS-unsigned.ipa
shasum -a 256 out/KugouIOS-unsigned.ipa
echo "完成: $PWD/out/KugouIOS-unsigned.ipa"
