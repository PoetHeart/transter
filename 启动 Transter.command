#!/bin/bash
set -eu

cd "$(dirname "$0")"
app="build/Transter.app"
bin="$app/Contents/MacOS/Transter"

needs_build=0
if [ ! -x "$bin" ] || [ ! -s "$app/Contents/Resources/English.sqlite" ]; then
  needs_build=1
elif [ -n "$(find Package.swift Resources Sources scripts/build_dictionary.py -type f -newer "$bin" -print -quit 2>/dev/null)" ]; then
  needs_build=1
fi

if [ "$needs_build" -eq 1 ]; then
  echo "检测到首次运行或代码已更新，正在构建 Transter..."
  ./scripts/build_app.sh
fi

if [ "${TRANSTER_NO_OPEN:-0}" != "1" ]; then
  modified=$(stat -f %m "$bin")
  for pid in $(pgrep -x -u "$(id -u)" Transter || true); do
    started=$(LC_ALL=C TZ=UTC ps -p "$pid" -o lstart=) || continue
    epoch=$(LC_ALL=C TZ=UTC date -j -f "%a %b %e %T %Y" "$started" +%s)
    if [ "$needs_build" -eq 1 ] || [ "$modified" -gt "$epoch" ]; then
      kill -TERM "$pid" 2>/dev/null || continue
      for (( retry=0; retry<50; retry++ )); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.1
      done
      if kill -0 "$pid" 2>/dev/null; then
        echo "旧版 Transter 尚未退出，请退出后重新启动。" >&2
        exit 1
      fi
    fi
  done
  open "$app"
fi

echo "Transter 已启动（位于屏幕右上角菜单栏，快捷键 ⌘⇧T 开始框选翻译）。"
