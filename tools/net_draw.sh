#!/usr/bin/env bash
# #588: two processes. A dedicated TDM server lets the clock run out on 0-0, 3-3, 4-3 and 3-4; a real client
# must hear and show two draws, then blue, then orange.
#   tools/net_draw.sh            (env: GODOT)
# Not in run_checks (it needs its own server); CI runs it in the late-join job.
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
export DRAW_VIEW="$DIR/server_view.json"
LOG="$DIR/server.log"
XDG_DATA_HOME="$DIR/srv" "$GODOT" --headless --path "$ROOT" res://tools/net_draw_server.tscn -- --server --master-server none --private --port "$PORT" --map quay --mode tdm --bots 0 > "$LOG" 2>&1 &
SRV=$!
trap 'kill "$SRV" 2>/dev/null; rm -rf "$DIR"' EXIT
for _i in $(seq 1 60); do
	grep -q "Server started on port" "$LOG" && break
	sleep 0.5
done
if ! grep -q "Server started on port" "$LOG"; then
	echo "server did not start:" >&2
	cat "$LOG" >&2
	exit 2
fi
XDG_DATA_HOME="$DIR/cli" timeout 90 "$GODOT" --headless --path "$ROOT" res://tools/check_net_draw.tscn -- "port=$PORT"
code=$?
if grep -E "SCRIPT ERROR" "$LOG" >/dev/null; then
	echo "server log has script errors:" >&2
	grep -E "SCRIPT ERROR" "$LOG" | head -5 >&2
	code=1
fi
exit $code
