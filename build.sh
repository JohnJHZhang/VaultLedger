#!/bin/zsh
# VaultLedger 一键构建：编译 .app → 生成背景与图标 → 打包 .dmg
set -e
cd "$(dirname "$0")"

APP_NAME="VaultLedger"
VERSION="1.0.0"
BUNDLE="build/${APP_NAME}.app"
SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
DMG="build/${APP_NAME}-${VERSION}.dmg"

echo "==> 清理"
rm -rf "${BUNDLE}" "${DMG}"
mkdir -p "${BUNDLE}/Contents/MacOS" "${BUNDLE}/Contents/Resources" build/dmgres

echo "==> 编译（release）"
swiftc -sdk "${SDK}" -swift-version 5 -O -whole-module-optimization \
  -o "${BUNDLE}/Contents/MacOS/${APP_NAME}" Sources/*.swift -lsqlite3

echo "==> 写入 Info.plist"
cat > "${BUNDLE}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key><string>com.johnjhzhang.vaultledger</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleSignature</key><string>????</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>©️JohnJHZhang</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.finance</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
PLIST

echo "==> 拷贝资源"
cp Resources/AppIcon.icns "${BUNDLE}/Contents/Resources/AppIcon.icns"

echo "==> Ad-hoc 签名"
codesign --force --deep --sign - "${BUNDLE}" 2>/dev/null || true
codesign --verify --deep --strict "${BUNDLE}" && echo "    签名校验通过"

echo "==> 生成 DMG 背景图"
swiftc -sdk "${SDK}" -o build/dmgbg Tools/DMGBackground.swift
./build/dmgbg build/dmgres

echo "==> 打包 DMG"
dmgbuild -s Tools/dmg_settings.py \
  -D app_path="${BUNDLE}" \
  -D bg_path=build/dmgres/background.png \
  -D icon_path=Resources/AppIcon.icns \
  "${APP_NAME}" "${DMG}" 2>&1 | grep -vi deprecated || true

if [ ! -f "${DMG}" ]; then
  echo "!! DMG 构建失败"
  exit 1
fi

echo "==> 生成安装界面预览图"
python3 Tools/dmg_preview.py build/dmgres/background@2x.png \
  Resources/AppIcon.icns build/dmgres/preview.png

echo "==> 校验镜像"
hdiutil verify "${DMG}" 2>&1 | grep -i "VALID" || true

echo "==> 整理发布包"
mkdir -p 发布包
rm -rf 发布包/*
cp "${DMG}" 发布包/
cp build/dmgres/preview.png 发布包/DMG安装界面预览.png
ditto "${BUNDLE}" 发布包/${APP_NAME}.app
(cd 发布包 && shasum -a 256 "${APP_NAME}-${VERSION}.dmg" > SHA256SUMS.txt)

echo ""
echo "==> 完成"
echo "    App : ${BUNDLE}"
echo "    DMG : ${DMG}  ($(du -h "${DMG}" | cut -f1))"
echo "    发布: 发布包/"
cat 发布包/SHA256SUMS.txt
