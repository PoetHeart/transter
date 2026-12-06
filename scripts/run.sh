#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
./scripts/build_app.sh
open build/Transter.app
