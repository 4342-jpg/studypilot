#!/bin/bash
# 在 macOS runner 上：装 XcodeGen、生成工程、编译未签名 .app、打包成 .ipa。
set -euo pipefail

echo "== 环境 =="
xcodebuild -version
sw_vers || true

echo "== 安装 XcodeGen =="
if ! command -v xcodegen >/dev/null 2>&1; then
  brew install xcodegen || brew upgrade xcodegen
fi
xcodegen --version

echo "== 生成 Xcode 工程 =="
xcodegen generate --spec project.yml

test -s Resources/quizbank.json

mkdir -p build
echo "== 编译（不签名，generic iOS device） =="
set +e
xcodebuild \
  -project StudyPilot.xcodeproj \
  -scheme StudyPilot \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  build > build/xcodebuild.log 2>&1
STATUS=$?
set -e

grep -E 'error:|warning: .*deprecat|BUILD SUCCEEDED|BUILD FAILED' build/xcodebuild.log | tail -60 || true
if [ "$STATUS" -ne 0 ]; then
  echo "编译失败，日志末尾："
  tail -120 build/xcodebuild.log
  exit "$STATUS"
fi

APP_PATH="build/DerivedData/Build/Products/Release-iphoneos/StudyPilot.app"
if [ ! -d "$APP_PATH" ]; then
  echo "找不到编译产物 $APP_PATH"
  tail -80 build/xcodebuild.log
  exit 1
fi

echo "== 产物自检 =="
test -f "$APP_PATH/PlugIns/StudyPilotBroadcast.appex/StudyPilotBroadcast"
test -f "$APP_PATH/quizbank.json"
test -f "$APP_PATH/studypilot_answer.wav"
test -f "$APP_PATH/PlugIns/StudyPilotBroadcast.appex/quizbank.json"
test -f "$APP_PATH/PlugIns/StudyPilotBroadcast.appex/studypilot_answer.wav"
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PATH/Info.plist"
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PATH/PlugIns/StudyPilotBroadcast.appex/Info.plist"
/usr/libexec/PlistBuddy -c 'Print :NSExtension:NSExtensionPointIdentifier' "$APP_PATH/PlugIns/StudyPilotBroadcast.appex/Info.plist"

echo "== 打包未签名 IPA =="
mkdir -p build/Payload
rm -rf build/Payload/StudyPilot.app
cp -R "$APP_PATH" build/Payload/StudyPilot.app
rm -rf build/Payload/StudyPilot.app/_CodeSignature
(cd build && zip -qry StudyPilot-unsigned.ipa Payload)
ls -lh build/StudyPilot-unsigned.ipa
