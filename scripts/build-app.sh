#!/bin/zsh
# 產生 Intel + Apple Silicon 通用的 RouteEats.app，輸出到 dist/
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
VERSION=${VERSION:-1.3.1}
APP="$ROOT/dist/RouteEats.app"
MIN_OS=14.0

echo "▸ 編譯 x86_64（Intel）"
swift build -c release --triple "x86_64-apple-macosx$MIN_OS"
echo "▸ 編譯 arm64（Apple Silicon）"
swift build -c release --triple "arm64-apple-macosx$MIN_OS"

echo "▸ 組合 App"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create \
  ".build/x86_64-apple-macosx/release/RouteEats" \
  ".build/arm64-apple-macosx/release/RouteEats" \
  -output "$APP/Contents/MacOS/RouteEats"

ICONSET="$ROOT/.build/AppIcon.iconset"
rm -rf "$ICONSET"
swiftc -O scripts/make-icon.swift -o .build/make-icon
.build/make-icon "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>zh_TW</string>
  <key>CFBundleDisplayName</key><string>RouteEats</string>
  <key>CFBundleName</key><string>RouteEats</string>
  <key>CFBundleExecutable</key><string>RouteEats</string>
  <key>CFBundleIdentifier</key><string>local.rstsai.RouteEats</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.food-and-drink</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSLocationWhenInUseUsageDescription</key><string>規劃路線與探索附近美食時，需要您的目前位置作為出發點。</string>
  <key>NSLocationUsageDescription</key><string>規劃路線與探索附近美食時，需要您的目前位置作為出發點。</string>
</dict>
</plist>
PLIST

echo "▸ Ad-hoc 簽章"
codesign --force --deep --sign - "$APP"

echo "▸ 完成：$APP"
lipo -archs "$APP/Contents/MacOS/RouteEats"
