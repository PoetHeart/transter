#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
./scripts/build_app.sh
pkill -x Transter 2>/dev/null || true
open build/Transter.app
