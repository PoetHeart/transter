#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

version="${1:-$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)}"
arch="$(uname -m)"

echo "==> Running unit tests..."
swift test

echo "==> Building Release Transter.app (v${version})..."
./scripts/build_app.sh

app="build/Transter.app"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"

identity="-"
if security find-identity -v -p codesigning | grep -q '"Transter Dev"'; then
  identity="Transter Dev"
fi
codesign --force --deep --sign "$identity" --entitlements Resources/Transter.entitlements "$app"
touch "$app"

plutil -lint "$app/Contents/Info.plist" >/dev/null
codesign --verify --deep --strict "$app"

out_dir="build/release"
rm -rf "$out_dir"
mkdir -p "$out_dir"

base_name="Transter-v${version}-macos-${arch}"
zip_path="$out_dir/${base_name}.zip"
dmg_path="$out_dir/${base_name}.dmg"

echo "==> Creating ZIP archive: $zip_path"
ditto -c -k --sequesterRsrc --keepParent "$app" "$zip_path"

echo "==> Creating DMG installer: $dmg_path"
stage_dir="$(mktemp -d "${TMPDIR:-/tmp}/transter-dmg.XXXXXX")"
trap 'rm -rf "$stage_dir"' EXIT
ditto "$app" "$stage_dir/Transter.app"
ln -s /Applications "$stage_dir/Applications"
hdiutil create -volname "Transter" -srcfolder "$stage_dir" -ov -format UDZO "$dmg_path" >/dev/null

(
  cd "$out_dir"
  shasum -a 256 "${base_name}.dmg" "${base_name}.zip" > SHA256SUMS.txt
)

echo "==> Release artifacts ready in $out_dir:"
ls -lh "$dmg_path" "$zip_path" "$out_dir/SHA256SUMS.txt"
cat "$out_dir/SHA256SUMS.txt"
