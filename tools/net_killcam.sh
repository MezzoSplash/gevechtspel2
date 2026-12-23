#!/usr/bin/env bash
# #624: a dedicated server and two clients. One ends the round with a killstreak, and both must see that
# streak in the final killcam: the killer, and the victim with only what came over the network.
#   tools/net_killcam.sh [delay] [los|rcxd|meteor|gravity]    delay: ms each way for both clients, with 15 ms jitter and 1% loss
# Like net_gravity.sh it is not in run_checks: it needs a server of its own.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
DELAY="${1:-0}"
STREAK="${2:-los}"
source "$(dirname "$0")/net_port.sh"
PORT="$(net_free_port)"
DIR="$(mktemp -d)"
LOG="$DIR/server.log"
XDG_DATA_HOME="$DIR/srv" "$GODOT" --headless --path "$ROOT" res://tools/net_killcam_server.tscn -- --server --master-server none \
	--port "$PORT" --map quay --mode ffa --bots 0 --time 10 --test-streak "$STREAK" > "$LOG" 2>&1 &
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
for role in killer victim; do
	XDG_DATA_HOME="$DIR/$role" timeout 120 "$GODOT" --headless --path "$ROOT" res://tools/check_net_killcam.tscn -- "port=$JOIN" "role=$role" "streak=$STREAK" > "$DIR/$role.log" 2>&1 &
	CLIENTS+=($!)
done
code=0
while kill -0 "${CLIENTS[0]}" 2>/dev/null && kill -0 "${CLIENTS[1]}" 2>/dev/null; do
	sleep 0.5
	if grep -q "SCRIPT ERROR: Parse Error" "$DIR"/{killer,victim}.log; then kill "${CLIENTS[@]}"; break; fi # no use waiting
done
for pid in "${CLIENTS[@]}"; do wait "$pid" || code=1; done
for role in killer victim; do echo "== $role"; grep -E "PASS|FAIL|OK|SCRIPT ERROR|\[killcam\]" "$DIR/$role.log" | uniq; done
if grep -hE "SCRIPT ERROR" -A2 "$DIR"/*.log | head -20 | grep .; then code=1; fi
[[ -n "${KEEP:-}" ]] && cp "$DIR"/*.log "$KEEP"/
exit $code
