#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
./scripts/build_app.sh
rsync -a --delete build/Transter.app/ /Applications/Transter.app/
codesign --verify --deep --strict /Applications/Transter.app
