#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi
# A locally pinned identity must never fall back to ad-hoc signing.
identity=$(git config --local --get transter.signingIdentity || true)
if [ -n "$identity" ]; then
  if ! security find-identity -v -p codesigning | awk -v pin="$identity" '$2 == pin { found=1 } END { exit !found }'; then
    echo "固定签名证书 $identity 不可用。请检查登录钥匙串中的证书、私钥和代码签名信任设置。" >&2
    exit 1
  fi
elif security find-identity -v -p codesigning | grep -q '"Transter Dev"'; then
  identity='Transter Dev'
else
  identity=-
  echo "使用临时签名，重新构建后可能需要再次授权。" >&2
fi
/usr/bin/python3 scripts/build_dictionary.py
swift build -c release
app=build/Transter.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [ ! -s Resources/AppIcon.icns ]; then
  swift scripts/generate_app_icon.swift
fi
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp .build/Dictionary/English.sqlite Resources/ECDICT-{LICENSE,NOTICE}.txt "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/"
if [ -n "${TRANSTER_RELEASE_VERSION:-}" ]; then
  plutil -replace CFBundleShortVersionString -string "$TRANSTER_RELEASE_VERSION" "$app/Contents/Info.plist"
fi
build_number="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
plutil -replace CFBundleVersion -string "$build_number" "$app/Contents/Info.plist"
cp "$(swift build -c release --show-bin-path)/Transter" "$app/Contents/MacOS/"
codesign --force --deep --sign "$identity" --entitlements Resources/Transter.entitlements "$app"
touch "$app"
