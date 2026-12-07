#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi
swift build -c release
app=build/Transter.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [ ! -s Resources/AppIcon.icns ]; then
  swift scripts/generate_app_icon.swift
fi
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/"
build_number="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
plutil -replace CFBundleVersion -string "$build_number" "$app/Contents/Info.plist"
cp "$(swift build -c release --show-bin-path)/Transter" "$app/Contents/MacOS/"
identity=-
if security find-identity -v -p codesigning | grep -q '"Transter Dev"'; then
  identity='Transter Dev'
else
  printf '\033[33m未找到 Transter Dev，将使用临时签名。可在钥匙串访问的证书助理中创建同名代码签名证书。\033[0m\n' >&2
fi
codesign --force --deep --sign "$identity" --entitlements Resources/Transter.entitlements "$app"
touch "$app"
