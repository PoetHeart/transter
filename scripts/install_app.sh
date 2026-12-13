#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
if [ "${1:-}" != "--prebuilt" ]; then
  ./scripts/build_app.sh
fi
codesign --verify --deep --strict build/Transter.app
test -s build/Transter.app/Contents/Resources/English.sqlite
rsync -a --delete build/Transter.app/ /Applications/Transter.app/
codesign --verify --deep --strict /Applications/Transter.app
