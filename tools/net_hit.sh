#!/usr/bin/env bash
# #628: how long after a shot does the shooter hear the hit? A dedicated server and one client; the server
# decides whether it hits, so the ping is part of it and the rest is ours.
#   tools/net_hit.sh [ping ms] [client fps]
# It is not in run_checks: it needs a server of its own.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
PING="${1:-0}"
FPS="${2:-60}"
source "$(dirname "$0")/net_port.sh"
PORT="$(net_free_port)"
DIR="$(mktemp -d)"
LOG="$DIR/server.log"
XDG_DATA_HOME="$DIR/srv" "$GODOT" --headless --path "$ROOT" res://tools/net_hit_server.tscn -- --server --master-server none \
	--port "$PORT" --map quay --mode ffa --bots 1 --time 10 > "$LOG" 2>&1 &
PIDS=($!)
trap 'kill "${PIDS[@]}" 2>/dev/null; wait 2>/dev/null; rm -rf "$DIR"' EXIT
for _i in $(seq 1 60); do
	grep -q "Server started on port" "$LOG" && break
	sleep 0.5
done
if ! grep -q "Server started on port" "$LOG"; then
	echo "server did not start" >&2
	cat "$LOG" >&2
	exit 2
fi
JOIN="$PORT"
if [[ "$PING" != 0 ]]; then
	JOIN="$(net_free_port)"
	python3 "$ROOT/tools/netsim_proxy.py" "$JOIN" "$PORT" "$((PING / 2))" 0 0 &
	PIDS+=($!)
fi
XDG_DATA_HOME="$DIR/client" timeout 100 "$GODOT" --headless --path "$ROOT" res://tools/check_net_hit.tscn -- "port=$JOIN" "rtt=$PING" "fps=$FPS" > "$DIR/client.log" 2>&1
code=$?
grep -E "PASS|FAIL|OK|SCRIPT ERROR|shot to hit" "$DIR/client.log"
if grep -hE "SCRIPT ERROR" -A2 "$DIR"/*.log | head -20 | grep .; then code=1; fi
exit $code
