#!/usr/bin/env bash
# #425 route 2: de master server met echte processen. Een master, een dedicated server die zich
# aanmeldt, een tweede met --private die dat niet doet, en een headless client (check_net_master) die
# in het menu (Join) de eerste in de online lijst ziet staan, met status, en de tweede niet.
# #426: daarna een tweede client (check_net_board) die op dezelfde master de Trials-ranglijst gebruikt:
# wereldrecord en gouden ghost binnenhalen, een run lopen en insturen, en zelf #1 worden.
#   tools/net_master.sh            (env: GODOT)
# Zoals net_spectate.sh zit dit niet in run_checks: het heeft eigen processen nodig en een eigen CI-job.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
source "$(dirname "$0")/net_port.sh"
MPORT="$(net_free_port)"
PORT="$(net_free_port)"
PRIV="$(net_free_port)"
DIR="$(mktemp -d)"
MLOG="$DIR/master.log"
LOG="$DIR/server.log"
PLOG="$DIR/private.log"
CLI="$DIR/client.log"
BLOG="$DIR/board.log"
MASTER="127.0.0.1:$MPORT"
XDG_DATA_HOME="$DIR/m" "$GODOT" --headless --path "$ROOT" res://scenes/main.tscn -- --master --master-port "$MPORT" > "$MLOG" 2>&1 &
MP=$!
SRV=""
PSRV=""
trap 'kill "$MP" $SRV $PSRV 2>/dev/null; rm -rf "$DIR"' EXIT
wait_for() { for _i in $(seq 1 "$3"); do grep -q "$1" "$2" && return 0; sleep 0.5; done; return 1; }
if ! wait_for "MASTER: listening" "$MLOG" 60; then
	echo "master did not start" >&2; cat "$MLOG" >&2; exit 2
fi
XDG_DATA_HOME="$DIR/s" "$GODOT" --headless --path "$ROOT" res://scenes/main.tscn -- --server --port "$PORT" --map quay --mode ffa --bots 0 --master-server "$MASTER" > "$LOG" 2>&1 &
SRV=$!
XDG_DATA_HOME="$DIR/p" "$GODOT" --headless --path "$ROOT" res://scenes/main.tscn -- --server --port "$PRIV" --map quay --mode ffa --bots 0 --master-server "$MASTER" --private > "$PLOG" 2>&1 &
PSRV=$!
wait_for "Server started on port" "$LOG" 90 || { echo "server did not start" >&2; cat "$LOG" >&2; exit 2; }
wait_for "Server started on port" "$PLOG" 90 || { echo "private server did not start" >&2; cat "$PLOG" >&2; exit 2; }
wait_for "MASTER: listed 127.0.0.1:$PORT" "$MLOG" 40
XDG_DATA_HOME="$DIR/c" timeout 90 "$GODOT" --headless --path "$ROOT" res://tools/check_net_master.tscn -- --master-server "$MASTER" "port=$PORT" "private=$PRIV" > "$CLI" 2>&1
code=$?
cat "$CLI"
XDG_DATA_HOME="$DIR/b" timeout 120 "$GODOT" --headless --path "$ROOT" res://tools/check_net_board.tscn -- --master-server "$MASTER" > "$BLOG" 2>&1
bcode=$?
cat "$BLOG"
[[ $bcode -ne 0 ]] && code=$bcode
fails=0
check() { if eval "$2"; then echo "  PASS $1"; else echo "  FAIL $1"; fails=$((fails + 1)); fi; }
check "the server announced itself" 'grep -q "MASTER: announced to $MASTER" "$LOG"'
check "the master checked and listed it" 'grep -q "MASTER: listed 127.0.0.1:$PORT" "$MLOG"'
check "the --private server never announced" '! grep -q "MASTER: announce" "$PLOG"'
check "the master never listed the --private server" '! grep -q "127.0.0.1:$PRIV" "$MLOG"'
check "no script errors on the master" '! grep -q "SCRIPT ERROR" "$MLOG"'
check "no script errors on the servers" '! grep -q "SCRIPT ERROR" "$LOG" "$PLOG"'
check "no script errors on the client" '! grep -q "SCRIPT ERROR" "$CLI"'
check "the master took both Trials runs" '[[ $(grep "MASTER: run townhouses_0" "$MLOG" | grep -vc "by Daisy") -eq 2 ]]'
check "the master took the daily run" 'grep -q "MASTER: run .* by Daisy" "$MLOG"'
check "no script errors on the board client" '! grep -q "SCRIPT ERROR" "$BLOG"'
if [[ $fails -gt 0 ]]; then
	echo "--- master log (tail) ---" >&2; tail -30 "$MLOG" >&2
	echo "--- server log (tail) ---" >&2; tail -30 "$LOG" >&2
	code=1
fi
echo "NET MASTER: $([[ $code -eq 0 ]] && echo OK || echo FAIL)"
exit $code
