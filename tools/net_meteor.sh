#!/usr/bin/env bash
# #619: a dedicated server and two clients in FFA. One rides three Meteors and runs on, the other
# watches: no refused positions, no jumps, and a strike without the streak does nothing.
#   tools/net_meteor.sh [delay]      delay: ms each way for both clients, with 15 ms jitter and 1% loss
# Like net_grenade.sh it is not in run_checks: it needs a server of its own.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
DELAY="${1:-0}"
source "$(dirname "$0")/net_port.sh"
PORT="$(net_free_port)"
DIR="$(mktemp -d)"
LOG="$DIR/server.log"
XDG_DATA_HOME="$DIR/srv" "$GODOT" --headless --path "$ROOT" res://tools/net_meteor_server.tscn -- --server --master-server none \
	--port "$PORT" --map quay --mode ffa --bots 0 --time 10 > "$LOG" 2>&1 &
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
if [[ "$DELAY" != 0 ]]; then
	JOIN="$(net_free_port)"
	python3 "$ROOT/tools/netsim_proxy.py" "$JOIN" "$PORT" "$DELAY" 15 0.01 &
	PIDS+=($!)
fi
CLIENTS=()
for role in user foe; do
	XDG_DATA_HOME="$DIR/$role" timeout 150 "$GODOT" --headless --path "$ROOT" res://tools/check_net_meteor.tscn -- "port=$JOIN" "role=$role" > "$DIR/$role.log" 2>&1 &
	CLIENTS+=($!)
done
code=0
for pid in "${CLIENTS[@]}"; do wait "$pid" || code=1; done
for role in user foe; do echo "== $role"; grep -E "PASS|FAIL|OK|SCRIPT ERROR" "$DIR/$role.log" | uniq; done
if grep -hE "SCRIPT ERROR" -A2 "$DIR"/*.log | head -20 | grep .; then code=1; fi
if grep -h "\[net\].*correct\|corrected" "$LOG"; then code=1; fi
grep -h "\[meteor\]" "$DIR"/*.log | sort -k3 -u
exit $code
