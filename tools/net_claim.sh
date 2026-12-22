#!/usr/bin/env bash
# Two-process network check for #141: a dedicated server on a free port plus the client half that claims
# a position it could not have reached. The server must refuse it, correct the client once, and the
# correction must glide instead of cutting.
#   tools/net_claim.sh
# Also compares the server's own count of corrections with what the client saw: one correction on the
# client means exactly one `[net] … correction` line in server.log, so a single bad claim cannot
# quietly cost two (the second would land inside the glide and turn it into a snap).
# run_checks.sh does not run this one: the runner has no server of its own, and a check that needs
# one is not a gate.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
# A per-run log: a leftover server from an earlier run holding the same file open would append at its
# own offset and its correction lines would silently double the server count below.
source "$(dirname "$0")/net_port.sh"
PORT="$(net_free_port)"
LOG="$(mktemp "${TMPDIR:-/tmp}/net_claim_server.XXXXXX.log")"
: > "$LOG"
# Its own user:// for every process: the player's saved streaks, classes and settings must not decide the
# result, and a test must not overwrite them.
DATA="$(mktemp -d)"
SRV=""
for _try in 1 2 3 4 5; do
	XDG_DATA_HOME="$DATA/srv" timeout 900 "$GODOT" --headless --path "$ROOT" -- --server --master-server none --port "$PORT" --map quay --mode ffa --bots 0 > "$LOG" 2>&1 &
	SRV=$!
	for _i in $(seq 1 60); do
		grep -q "Server started on port" "$LOG" && break
		grep -q "Could not host on port" "$LOG" && break
		sleep 0.5
	done
	grep -q "Server started on port" "$LOG" && break
	kill "$SRV" 2>/dev/null
	wait "$SRV" 2>/dev/null
	SRV=""
	echo "port $PORT busy, retry $_try" >&2
	sleep 2
done
KEEP="${TMPDIR:-/tmp}/net_claim_fail_server.log"
trap 'kill "$SRV" 2>/dev/null; [[ "${rc:-0}" -ne 0 ]] && cp "$LOG" "$KEEP" 2>/dev/null; wait "$SRV" 2>/dev/null; rm -rf "$LOG" "$DATA"' EXIT
for _i in $(seq 1 60); do
	grep -q "Server started on port" "$LOG" && break
	sleep 0.5
done
if ! grep -q "Server started on port" "$LOG"; then
	echo "server did not start; see $LOG" >&2
	exit 2
fi
OUT="$(mktemp)"
XDG_DATA_HOME="$DATA/cli" "$GODOT" --headless --path "$ROOT" res://tools/check_net_claim.tscn -- "port=$PORT" 2>&1 | tee "$OUT"
rc=${PIPESTATUS[0]}
sleep 0.5 # the server writes its last lines after the client leaves
if grep -qE "SCRIPT ERROR" "$LOG"; then
	echo "FAIL script error on the server"; grep -E "SCRIPT ERROR" "$LOG" | head -3; exit 1
fi
client=$(sed -n 's/^CORRECTIONS total=\([0-9]*\).*/\1/p' "$OUT" | tail -1)
# Server count: every correction line carries its count — `first=1` for a first correction,
# `count=K` for a summary (window rollover or the flush at leave). Sum those.
server=$(grep " correction peer=" "$LOG" | sed -n 's/.*first=1.*/1/p; s/.*count=\([0-9]*\).*/\1/p' | awk '{s+=$1} END{print s+0}')
echo "corrections: client=$client server=$server"
# Flood, second pass: its own connection, so the peer's accepted metres are the flood and nothing else.
FLOOD_OUT="$(mktemp)"
XDG_DATA_HOME="$DATA/flood" GSP_CLAIM_FLOOD_ONLY=1 timeout 300 "$GODOT" --headless --path "$ROOT" res://tools/check_net_claim.tscn -- "port=$PORT" > "$FLOOD_OUT" 2>&1
fl=$(sed -n 's/^FLOOD secs=\([0-9.]*\) cap=\([0-9.]*\).*peer=\([0-9]*\)/\1 \2 \3/p' "$FLOOD_OUT" | tail -1)
sleep 0.5
if [[ -n "$fl" ]]; then
	read -r fsecs fcap fpeer <<< "$fl"
	line=$(grep "claim_accepted peer=$fpeer " "$LOG" | tail -1)
	mh=$(sed -n 's/.* h=\([0-9.]*\).*/\1/p' <<< "$line")
	mv=$(sed -n 's/.* v=\([0-9.]*\).*/\1/p' <<< "$line")
	# #141: the bound uses the SERVER's window and cap from the claim_accepted line (first to last accepted
	# claim, server clock), not the client's loop time: claims still in flight land after the client stops.
	ssecs=$(sed -n 's/.* secs=\([0-9.]*\).*/\1/p' <<< "$line")
	scap=$(sed -n 's/.* cap=\([0-9.]*\).*/\1/p' <<< "$line")
	if [[ -z "$ssecs" || -z "$scap" ]]; then
		echo "FAIL the server's claim_accepted line has no secs/cap for the flood peer"; rc=1
	fi
	fsecs="${ssecs:-0}"; fcap="${scap:-0}"
	# Horizontaal en verticaal hebben hun eigen cap en dus hun eigen grens: op Quay valt een pawn
	# legitiem 20-40 m, en dat mag niet als "lek" in de horizontale grens meetellen.
	# Exact token-bucket invariant: one full bucket (cap x NET_CLAIM_MAX_DT) plus cap x window. No margin.
	# Exacte invariant: h <= emmer_max + cap x (t_last - t_first) + 0,001 x N. Geen andere marge.
	fn=$(sed -n 's/.* n=\([0-9]*\).*/\1/p' <<< "$line")
	fms=$(sed -n 's/.* ms=\([0-9]*\).*/\1/p' <<< "$line")
	fn=${fn:-0}
	bound_h=$(awk -v c="$fcap" -v t="$fsecs" -v n="$fn" 'BEGIN{printf "%.1f", c*t + c*0.5 + 0.001*n}')
	bound_v=$(awk -v v="${NET_CLAIM_V_CAP:-45}" -v t="$fsecs" -v n="$fn" 'BEGIN{printf "%.1f", v*t + v*0.5 + 0.001*n}')
	echo "flood: accepted h=${mh:-?} m (bound $bound_h), v=${mv:-?} m (bound $bound_v), server window ${fms:-?}ms (${fsecs}s) cap ${fcap} claims ${fn}"
	if [[ -z "$mh" || -z "$mv" ]]; then
		echo "FAIL the server logged no accepted metres for the flood peer"; rc=1
	else
		if awk -v m="$mh" -v b="$bound_h" 'BEGIN{exit !(m>b)}'; then
			echo "FAIL horizontal $mh m over the $bound_h m bound"; rc=1
		fi
		if awk -v m="$mv" -v b="$bound_v" 'BEGIN{exit !(m>b)}'; then
			echo "FAIL vertical $mv m over the $bound_v m bound"; rc=1
		fi
	fi
else
	echo "FAIL the flood pass printed no FLOOD line"; rc=1
fi

# #141 phase 5 in its own pass: a client that inflates its own clock. The body's distance says nothing
# (a respawn or a fall counts in it), so what it must not keep is what the SERVER accepted.
CHEAT_OUT="/tmp/gsp_cheat_out.log"
XDG_DATA_HOME="$DATA/cheat" GSP_CLAIM_CHEAT_ONLY=1 timeout 300 "$GODOT" --headless --path "$ROOT" res://tools/check_net_claim.tscn -- "port=$PORT" > "$CHEAT_OUT" 2>&1
cheat=$(grep -m1 "CHEAT secs=" "$CHEAT_OUT" | tr -d "\r")
if [[ -n "$cheat" ]]; then
	read -r cs cc cpeer <<< "${cheat#CHEAT }"
	csecs=${cs#secs=}; ccap=${cc#cap=}
	cheat_peer=$(sed -n 's/.*peer=\([0-9]*\).*/\1/p' <<< "$cheat")
	cline=$(grep "claim_accepted peer=$cheat_peer " "$LOG" | tail -1)
	ch=$(sed -n 's/.* h=\([0-9.]*\).*/\1/p' <<< "$cline")
	cv=$(sed -n 's/.* v=\([0-9.]*\).*/\1/p' <<< "$cline")
	cwin=$(sed -n 's/.* secs=\([0-9.]*\).*/\1/p' <<< "$cline")
	ccapmax=$(sed -n 's/.* cap=\([0-9.]*\).*/\1/p' <<< "$cline")
	cbound=$(awk -v c="${ccapmax:-$ccap}" -v t="${cwin:-0}" 'BEGIN{printf "%.1f", c*t + c*0.5}')
	echo "cheat: accepted h=${ch:-?} m (bound $cbound), v=${cv:-?} m"
	if [[ -z "$ch" ]]; then
		echo "FAIL the server logged no accepted metres for the cheat peer"; rc=1
	elif awk -v m="$ch" -v b="$cbound" 'BEGIN{exit !(m>b)}'; then
		echo "FAIL the inflated clock accepted $ch m over the $cbound m bound"; rc=1
	fi
else
	echo "FAIL the cheat pass printed no CHEAT line (see $CHEAT_OUT)"; rc=1
fi

rm -f "$FLOOD_OUT"
if [[ -z "$client" ]]; then
	echo "FAIL the client did not report its correction count"; rc=1
elif [[ "$client" != "$server" ]]; then
	echo "FAIL client saw $client corrections, the server logged $server"
	rc=1
fi
rm -f "$OUT"
if [[ $rc -eq 0 ]]; then
	echo "NET CLAIM NET CHECK: OK"
else
	echo "NET CLAIM NET CHECK: FAILED"
	cp "$LOG" "$KEEP" 2>/dev/null && echo "server log kept at $KEEP"
fi
exit $rc
