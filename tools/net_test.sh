#!/bin/bash
# LAN multiplayer across SEPARATE game processes (real sockets, real discovery, the real screens).
#   tools/net_test.sh            # all scenarios
#   tools/net_test.sh match      # one scenario: match | reconnect | hostcrash | full | tournament | latency
# Each process is the full game run headless with a scripted player (tests/net_bot.gd); logs are
# JSON lines checked by tools/net_check.py. Output folder: $OUT (default: a temp dir).
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
[ -x "$GODOT" ] || GODOT="$(command -v godot)"
OUT="${OUT:-$(mktemp -d)}"
mkdir -p "$OUT"
"$GODOT" --headless --path . --import >/dev/null 2>&1
PIDS=()

bot() {  # bot <name> <json>   (runs in the background)
  "$GODOT" --headless --path . -- "--netbot=$2" >"$OUT/$1.out" 2>&1 &
  PIDS+=($!)
  echo $! > "$OUT/$1.pid"
}
wait_log() {  # wait_log <file> <python-expr over list L of dicts> <timeout>
  local end=$((SECONDS + $3))
  while [ $SECONDS -lt $end ]; do
    if [ -f "$1" ] && python3 -I -c "import json,sys;L=[json.loads(l) for l in open(sys.argv[1]) if l.strip()];sys.exit(0 if ($2) else 1)" "$1" 2>/dev/null; then
      return 0
    fi
    sleep 0.3
  done
  return 1
}
field() {  # field <file> <ev> <key>
  python3 -I -c "import json,sys;L=[json.loads(l) for l in open(sys.argv[1]) if l.strip()];print(next((d.get(sys.argv[3],'') for d in L if d.get('ev')==sys.argv[2]),''))" "$1" "$2" "$3"
}
finish() { for p in "${PIDS[@]}"; do wait "$p" 2>/dev/null; done; PIDS=(); }

ROOM_BATTLE='"config":{"mode":2,"board_size":5,"win_length":4,"hp_enabled":true,"energy_enabled":true,"items_level":2}'

scenario_match() {  # host + player (discovery) + spectator (room code), then a rematch
  local d="$OUT/match"; mkdir -p "$d"
  bot match_host "{\"role\":\"host\",\"name\":\"AYA\",\"log\":\"$d/host.jsonl\",\"room\":{\"name\":\"MATCH DOJO\",$ROOM_BATTLE,\"capacity\":3},\"start_with\":3,\"rematches\":1,\"quit_after\":90,\"latency\":${LAT:-0}}"
  wait_log "$d/host.jsonl" "any(d['ev']=='hosted' for d in L)" 10 || { echo "host did not start"; return 1; }
  local code; code=$(field "$d/host.jsonl" hosted code)
  bot match_a "{\"role\":\"join\",\"name\":\"BO\",\"find\":\"discovery\",\"room_name\":\"MATCH DOJO\",\"log\":\"$d/a.jsonl\",\"quit_after\":90,\"latency\":${LAT:-0}}"
  bot match_s "{\"role\":\"join\",\"name\":\"CY\",\"find\":\"code\",\"code\":\"$code\",\"spectate\":true,\"log\":\"$d/s.jsonl\",\"quit_after\":90,\"latency\":${LAT:-0}}"
  finish
  python3 -I tools/net_check.py match "$d"
}

scenario_latency() { LAT=150 OUT="$OUT/lat" scenario_match_wrapper; }
scenario_match_wrapper() { mkdir -p "$OUT"; scenario_match; }

scenario_reconnect() {  # the player's app is killed mid-match and restarted with its rejoin token
  local d="$OUT/reconnect"; mkdir -p "$d"
  bot rc_host "{\"role\":\"host\",\"name\":\"AYA\",\"log\":\"$d/host.jsonl\",\"room\":{\"name\":\"RECON DOJO\",\"config\":{\"mode\":1,\"board_size\":6,\"win_length\":5},\"capacity\":2,\"spectators\":false},\"start_with\":2,\"grace\":30,\"think\":0.4,\"quit_after\":120}"
  wait_log "$d/host.jsonl" "any(d['ev']=='hosted' for d in L)" 10 || return 1
  local addr; addr=$(field "$d/host.jsonl" hosted address)
  local ip=${addr%:*} port=${addr##*:}
  bot rc_a "{\"role\":\"join\",\"name\":\"BO\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"log\":\"$d/a1.jsonl\",\"think\":0.4,\"quit_after\":120}"
  wait_log "$d/a1.jsonl" "any(d['ev']=='batch' and d['seq']>=4 for d in L)" 40 || { echo "no progress before the crash"; finish; return 1; }
  kill -9 "$(cat "$OUT/rc_a.pid")"; echo "  killed the player's process (kill -9)"
  local tok; tok=$(field "$d/a1.jsonl" joined token)
  wait_log "$d/host.jsonl" "any(d['ev']=='notice' and 'LOST CONNECTION' in d['text'] for d in L)" 20
  bot rc_a2 "{\"role\":\"join\",\"name\":\"BO\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"token\":\"$tok\",\"log\":\"$d/a2.jsonl\",\"think\":0.4,\"quit_after\":100}"
  finish
  python3 -I tools/net_check.py reconnect "$d"
}

scenario_hostcrash() {  # the host's process dies mid-match: the client must cancel, not carry on
  local d="$OUT/hostcrash"; mkdir -p "$d"
  bot hc_host "{\"role\":\"host\",\"name\":\"AYA\",\"log\":\"$d/host.jsonl\",\"room\":{\"name\":\"CRASH DOJO\",\"config\":{\"mode\":1,\"board_size\":7,\"win_length\":5},\"capacity\":2},\"start_with\":2,\"think\":0.5,\"quit_after\":60}"
  wait_log "$d/host.jsonl" "any(d['ev']=='hosted' for d in L)" 10 || return 1
  bot hc_a "{\"role\":\"join\",\"name\":\"BO\",\"find\":\"discovery\",\"room_name\":\"CRASH DOJO\",\"log\":\"$d/a.jsonl\",\"think\":0.5,\"reconnect\":6,\"quit_after\":60}"
  wait_log "$d/a.jsonl" "any(d['ev']=='batch' and d['seq']>=3 for d in L)" 30 || { finish; return 1; }
  kill -9 "$(cat "$OUT/hc_host.pid")"; echo "  killed the host's process (kill -9)"
  finish
  python3 -I tools/net_check.py hostcrash "$d"
}

scenario_full() {  # passwords and a full room
  local d="$OUT/full"; mkdir -p "$d"
  bot fr_host "{\"role\":\"host\",\"name\":\"AYA\",\"log\":\"$d/host.jsonl\",\"password\":\"TEA\",\"room\":{\"name\":\"FULL DOJO\",\"capacity\":2,\"spectators\":false},\"start_with\":9,\"quit_after\":14}"
  wait_log "$d/host.jsonl" "any(d['ev']=='hosted' for d in L)" 10 || return 1
  local addr; addr=$(field "$d/host.jsonl" hosted address); local ip=${addr%:*} port=${addr##*:}
  bot fr_wrong "{\"role\":\"join\",\"name\":\"EVE\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"password\":\"COFFEE\",\"log\":\"$d/wrong.jsonl\",\"quit_after\":10}"
  bot fr_none "{\"role\":\"join\",\"name\":\"FAY\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"log\":\"$d/none.jsonl\",\"quit_after\":10}"
  bot fr_ok "{\"role\":\"join\",\"name\":\"BO\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"password\":\"TEA\",\"log\":\"$d/ok.jsonl\",\"quit_after\":12}"
  wait_log "$d/ok.jsonl" "any(d['ev']=='joined' for d in L)" 10
  bot fr_late "{\"role\":\"join\",\"name\":\"GUS\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"password\":\"TEA\",\"log\":\"$d/late.jsonl\",\"quit_after\":10}"
  finish
  python3 -I tools/net_check.py full "$d"
}

scenario_tournament() {  # 4 separate processes play a whole bracket
  local d="$OUT/tournament"; mkdir -p "$d"
  bot t_host "{\"role\":\"host\",\"name\":\"AYA\",\"log\":\"$d/host.jsonl\",\"room\":{\"name\":\"CUP DOJO\",\"config\":{\"mode\":1,\"board_size\":4,\"win_length\":3},\"capacity\":4,\"tournament\":true},\"start_with\":4,\"quit_after\":150}"
  wait_log "$d/host.jsonl" "any(d['ev']=='hosted' for d in L)" 10 || return 1
  for n in BO CY DAN; do
    bot "t_$n" "{\"role\":\"join\",\"name\":\"$n\",\"find\":\"discovery\",\"room_name\":\"CUP DOJO\",\"log\":\"$d/$n.jsonl\",\"quit_after\":150}"
  done
  finish
  python3 -I tools/net_check.py tournament "$d"
}

PARTY_CFG='"config":{"mode":3,"players":8,"board_size":10,"win_length":4,"hp_enabled":true,"max_hp":3,"energy_enabled":false,"obstacles_enabled":true,"items_enabled":true,"tiebreak":1}'

PARTY4_CFG='"config":{"mode":3,"players":4,"board_size":8,"win_length":4,"hp_enabled":true,"max_hp":3,"energy_enabled":false,"obstacles_enabled":true,"items_enabled":true,"tiebreak":1}'

scenario_party8() {  # 8 seats: host + 3 players (discovery, room code, address) + 4 CPUs; countdown, deltas, ranking
  local d="$OUT/party8"; mkdir -p "$d"
  bot p8_host "{\"role\":\"host\",\"name\":\"AYA\",\"log\":\"$d/host.jsonl\",\"room\":{\"name\":\"PARTY DOJO\",$PARTY_CFG,\"capacity\":12},\"cpus\":[0,1,2,1],\"start_with\":4,\"countdown\":2,\"cpu_delay\":0.15,\"think\":0.12,\"rematches\":1,\"quit_after\":170,\"latency\":${LAT:-0}}"
  wait_log "$d/host.jsonl" "any(d['ev']=='hosted' for d in L)" 10 || { echo "host did not start"; return 1; }
  local code addr; code=$(field "$d/host.jsonl" hosted code); addr=$(field "$d/host.jsonl" hosted address)
  local ip=${addr%:*} port=${addr##*:}
  bot p8_a "{\"role\":\"join\",\"name\":\"BO\",\"find\":\"discovery\",\"room_name\":\"PARTY DOJO\",\"log\":\"$d/a.jsonl\",\"think\":0.12,\"quit_after\":170,\"latency\":${LAT:-0}}"
  bot p8_b "{\"role\":\"join\",\"name\":\"CY\",\"find\":\"code\",\"code\":\"$code\",\"log\":\"$d/b.jsonl\",\"think\":0.12,\"quit_after\":170,\"latency\":${LAT:-0}}"
  bot p8_c "{\"role\":\"join\",\"name\":\"DAN\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"log\":\"$d/c.jsonl\",\"think\":0.12,\"quit_after\":170,\"latency\":${LAT:-0}}"
  finish
  python3 -I tools/net_check.py party8 "$d"
}

scenario_partylatency() { LAT=120 OUT="$OUT/plat" scenario_party8_wrapper; }
scenario_party8_wrapper() { mkdir -p "$OUT"; scenario_party8; }

scenario_partyreconnect() {  # a party player's app is killed mid-match and rejoins its seat; the match goes on
  local d="$OUT/partyreconnect"; mkdir -p "$d"
  bot pr_host "{\"role\":\"host\",\"name\":\"AYA\",\"log\":\"$d/host.jsonl\",\"room\":{\"name\":\"PARTY RECON\",$PARTY4_CFG,\"capacity\":8},\"cpus\":[1],\"start_with\":3,\"countdown\":1,\"cpu_delay\":0.2,\"think\":0.3,\"grace\":30,\"quit_after\":150}"
  wait_log "$d/host.jsonl" "any(d['ev']=='hosted' for d in L)" 10 || return 1
  local addr; addr=$(field "$d/host.jsonl" hosted address); local ip=${addr%:*} port=${addr##*:}
  bot pr_a "{\"role\":\"join\",\"name\":\"BO\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"log\":\"$d/a1.jsonl\",\"think\":0.3,\"quit_after\":150}"
  bot pr_b "{\"role\":\"join\",\"name\":\"CY\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"log\":\"$d/b.jsonl\",\"think\":0.3,\"quit_after\":150}"
  wait_log "$d/a1.jsonl" "any(d['ev']=='batch' and d['seq']>=6 for d in L)" 60 || { echo "no progress before the crash"; finish; return 1; }
  kill -9 "$(cat "$OUT/pr_a.pid")"; echo "  killed a player's process (kill -9)"
  local tok; tok=$(field "$d/a1.jsonl" joined token)
  wait_log "$d/host.jsonl" "any(d['ev']=='notice' and 'LOST CONNECTION' in d['text'] for d in L)" 20
  bot pr_a2 "{\"role\":\"join\",\"name\":\"BO\",\"find\":\"ip\",\"ip\":\"$ip\",\"port\":$port,\"token\":\"$tok\",\"log\":\"$d/a2.jsonl\",\"think\":0.3,\"quit_after\":120}"
  finish
  python3 -I tools/net_check.py partyreconnect "$d"
}

ALL="match reconnect hostcrash full tournament latency party8 partyreconnect partylatency"
FAILED=0
for s in ${1:-$ALL}; do
  echo "== $s"
  if "scenario_$s"; then echo "   PASS"; else echo "   FAIL"; FAILED=$((FAILED + 1)); fi
done
echo "logs: $OUT"
exit $FAILED
