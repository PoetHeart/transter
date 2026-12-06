#!/bin/bash
set -eu

cd "$(dirname "$0")"
app="build/Transter.app"
bin="$app/Contents/MacOS/Transter"

needs_build=0
if [ ! -x "$bin" ]; then
  needs_build=1
elif [ -n "$(find Package.swift Resources Sources -type f -newer "$bin" -print -quit 2>/dev/null)" ]; then
  needs_build=1
fi

if [ "$needs_build" -eq 1 ]; then
  echo "检测到首次运行或代码已更新，正在构建 Transter..."
  ./scripts/build_app.sh
  pkill -x Transter 2>/dev/null || true
fi

if [ "${TRANSTER_NO_OPEN:-0}" != "1" ]; then
  open "$app"
fi

echo "Transter 已启动（位于屏幕右上角菜单栏，快捷键 ⌘⇧T 开始框选翻译）。"
