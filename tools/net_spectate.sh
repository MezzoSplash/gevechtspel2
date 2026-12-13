#!/usr/bin/env bash
# #431: kijken zonder te spelen, met twee echte processen. Een dedicated server speelt FFA op Quay met
# vier bots en één kijkerplaats; een headless client komt kijken (check_net_spectate) en een tweede
# kijker wordt geweigerd omdat de plaats bezet is.
#   tools/net_spectate.sh            (env: GODOT)
# Zoals net_late_join.sh zit dit niet in run_checks: het heeft een eigen server nodig en een eigen CI-job.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
source "$(dirname "$0")/net_port.sh"
PORT="$(net_free_port)"
DIR="$(mktemp -d)"
LOG="$DIR/server.log"
CLI="$DIR/client.log"
EXTRA="$DIR/extra.log"
XDG_DATA_HOME="$DIR/srv" "$GODOT" --headless --path "$ROOT" res://scenes/main.tscn -- --server --port "$PORT" --map quay --mode ffa --bots 4 --spectators 1 > "$LOG" 2>&1 &
SRV=$!
CHK=""
trap 'kill "$SRV" $CHK 2>/dev/null; rm -rf "$DIR"' EXIT
for _i in $(seq 1 60); do
	grep -q "Server started on port" "$LOG" && break
	sleep 0.5
done
if ! grep -q "Server started on port" "$LOG"; then
	echo "server did not start; see below" >&2
	cat "$LOG" >&2
	exit 2
fi
sleep 4 # de bots staan er
XDG_DATA_HOME="$DIR/cli" SPECTATE_SERVER_LOG="$LOG" "$GODOT" --headless --path "$ROOT" res://tools/check_net_spectate.tscn -- "port=$PORT" > "$CLI" 2>&1 &
CHK=$!
# Zodra de eerste kijker binnen is: een tweede kijker, die moet worden geweigerd (één plaats).
for _i in $(seq 1 120); do
	grep -q "watches (1/1" "$LOG" && break
	sleep 0.5
done
XDG_DATA_HOME="$DIR/extra" timeout 12 "$GODOT" --headless --path "$ROOT" res://scenes/main.tscn -- --connect "127.0.0.1:$PORT" --spectate > "$EXTRA" 2>&1
wait "$CHK"
code=$?
cat "$CLI"
fails=0
check() { if eval "$2"; then echo "  PASS $1"; else echo "  FAIL $1"; fails=$((fails + 1)); fi; }
check "the server took the first spectator" 'grep -q "watches (1/1" "$LOG"'
check "the second spectator was refused: one slot" 'grep -q "spectator slots full (1)" "$LOG"'
check "the server spawned no pawn for a spectator" '! grep -q "_spawn_player called" "$LOG"'
check "the server heard who the spectator follows" 'grep -q "spectator .* follows" "$LOG"'
check "no script errors on the server" '! grep -q "SCRIPT ERROR" "$LOG"'
check "no script errors on the second client" '! grep -q "SCRIPT ERROR" "$EXTRA"'
check "no script errors on the watching client" '! grep -q "SCRIPT ERROR" "$CLI"'
if [[ $fails -gt 0 ]]; then
	echo "--- server log (tail) ---" >&2
	tail -40 "$LOG" >&2
	code=1
fi
echo "NET SPECTATE: $([[ $code -eq 0 ]] && echo OK || echo FAIL)"
exit $code
