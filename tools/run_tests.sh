#!/bin/bash
# Run the headless test suite with a watchdog (macOS has no `timeout`).
#   tools/run_tests.sh            # normal run
#   tools/run_tests.sh soak       # long AI-vs-AI soak
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
[ -x "$GODOT" ] || GODOT="$(command -v godot)"
LIMIT="${LIMIT:-240}"
OUT="$(mktemp)"
"$GODOT" --headless --path . --import >/dev/null 2>&1
if [ "$1" = "soak" ]; then
  "$GODOT" --headless --path . --script res://tests/run_tests.gd -- soak >"$OUT" 2>&1 &
else
  "$GODOT" --headless --path . --script res://tests/run_tests.gd >"$OUT" 2>&1 &
fi
PID=$!
( sleep "$LIMIT"; kill -9 $PID 2>/dev/null ) &
WATCH=$!
wait $PID
CODE=$?
kill $WATCH 2>/dev/null
grep -v '^\s*$' "$OUT"
rm -f "$OUT"
exit $CODE
