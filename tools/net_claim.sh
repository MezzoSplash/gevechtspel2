#!/usr/bin/env bash
# Two-process network check for #141: a dedicated server on a free port plus the client half that claims
# a position it could not have reached. The server must refuse it and correct the client.
#   tools/net_claim.sh
# run_checks.sh does not run this one: the runner has no server of its own, and a check that needs
# one is not a gate.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
source "$(dirname "$0")/net_port.sh"
PORT="$(net_free_port)"
LOG="$(mktemp "${TMPDIR:-/tmp}/net_claim_server.XXXXXX.log")"
"$GODOT" --headless --path "$ROOT" -- --server --port "$PORT" --map quay --mode ffa --bots 0 > "$LOG" 2>&1 &
SRV=$!
trap 'kill "$SRV" 2>/dev/null; rm -f "$LOG"' EXIT
for _i in $(seq 1 60); do
	grep -q "Server started on port" "$LOG" && break
	sleep 0.5
done
if ! grep -q "Server started on port" "$LOG"; then
	echo "server did not start; see $LOG" >&2
	exit 2
fi
"$GODOT" --headless --path "$ROOT" res://tools/check_net_claim.tscn -- "port=$PORT"
rc=$?
if grep -qE "SCRIPT ERROR" "$LOG"; then
	echo "FAIL script error on the server"; grep -E "SCRIPT ERROR" "$LOG" | head -3; exit 1
fi
exit $rc
