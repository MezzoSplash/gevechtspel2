#!/usr/bin/env bash
# #250 step 2: two processes. A dedicated server plays CTF on Quay with bots for a while, then a client
# joins late and checks it sees the same scores, flags, pickup pads and HP/armour as the server.
#   tools/net_late_join.sh            (env: GODOT, LATE_JOIN_WAIT seconds before the join, default 20)
# Like net_grenade.sh it is not in run_checks: a check that needs its own server is run by hand or in
# the CI job that starts one.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
WAIT="${LATE_JOIN_WAIT:-20}"
source "$(dirname "$0")/net_port.sh"
PORT="$(net_free_port)"
DIR="$(mktemp -d)"
export LATE_JOIN_SNAPSHOT="$DIR/server_view.json"
LOG="$DIR/server.log"
XDG_DATA_HOME="$DIR/srv" "$GODOT" --headless --path "$ROOT" res://tools/net_late_join_server.tscn -- --server --master-server none --port "$PORT" --map quay --mode ctf --bots 6 > "$LOG" 2>&1 &
SRV=$!
trap 'kill "$SRV" 2>/dev/null; rm -rf "$DIR"' EXIT
for _i in $(seq 1 60); do
	grep -q "Server started on port" "$LOG" && break
	sleep 0.5
done
if ! grep -q "Server started on port" "$LOG"; then
	echo "server did not start; see $LOG" >&2
	cat "$LOG" >&2
	exit 2
fi
sleep "$WAIT"
XDG_DATA_HOME="$DIR/cli" "$GODOT" --headless --path "$ROOT" res://tools/check_net_late_join.tscn -- "port=$PORT"
code=$?
if grep -E "SCRIPT ERROR" "$LOG" >/dev/null; then
	echo "server log has script errors:" >&2
	grep -E "SCRIPT ERROR" "$LOG" | head -5 >&2
	code=1
fi
exit $code
