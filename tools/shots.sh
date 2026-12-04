#!/bin/bash
# Capture screenshots of screens (opens the game window briefly for each one).
#   tools/shots.sh <out_dir> [WxH] [screen ...]
# Default screens: every menu screen plus a game in progress.
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${1:-/tmp/xo_shots}"; shift
SIZE="${1:-1280x720}"; shift
mkdir -p "$OUT"
CLASSIC='{"mode":0,"board_size":3,"win_length":3}'
BATTLE='{"mode":2,"board_size":5,"win_length":4,"hp_enabled":true,"energy_enabled":true,"max_hp":5,"items_level":1,"demon_level":1,"seed_value":5}'
declare -a SPECS
if [ $# -gt 0 ]; then
  for s in "$@"; do SPECS+=("$s"); done
else
  SPECS=("main_menu" "mode_select" "advanced_settings:{\"mode\":2}" "player_setup:{\"config\":$CLASSIC}" "how_to_play" "match_history" "settings_screen"
         "game_screen:{\"config\":$BATTLE,\"p1\":{\"name\":\"AYA\",\"cpu\":false},\"p2\":{\"name\":\"CPU\",\"cpu\":true,\"level\":1}}")
fi
for spec in "${SPECS[@]}"; do
  name="${spec%%:*}"
  args="{}"
  [ "$spec" != "$name" ] && args="${spec#*:}"
  file="$OUT/${name}_${SIZE}.png"
  "$GODOT" --path . --resolution "$SIZE" -- "--shot=${name},${file},${args}" >"$OUT/${name}.log" 2>&1 &
  PID=$!
  ( sleep 25; kill -9 $PID 2>/dev/null ) &
  W=$!
  wait $PID
  kill $W 2>/dev/null
  echo "${name}: $( [ -f "$file" ] && echo ok || echo MISSING )  $(grep -E 'SCRIPT ERROR|ERROR:' "$OUT/${name}.log" | head -3 | tr '\n' ' ')"
done
