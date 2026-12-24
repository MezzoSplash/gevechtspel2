#!/usr/bin/env bash
# Run Godot import + all headless checks in tools/. Exit != 0 if any check fails.
# Usage: tools/run_checks.sh [name-filter]   (env: GODOT, CHECK_TIMEOUT=120)
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
TIMEOUT="${CHECK_TIMEOUT:-120}"
FILTER="${1:-}"

if [[ -n "${GODOT:-}" ]]; then :
elif [[ -x /workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 ]]; then GODOT=/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64
elif command -v godot >/dev/null; then GODOT="$(command -v godot)"
elif [[ -x "$HOME/.local/bin/godot" ]]; then GODOT="$HOME/.local/bin/godot"
else echo "Godot not found; set GODOT=..." >&2; exit 2; fi
echo "Godot: $GODOT ($("$GODOT" --version 2>/dev/null))"

# Skipped on purpose: shot_*/_shot (need a real screen for screenshots),
# stress_host_join (long multi-client stress run), _check_guns (manual viewer).
# check_net_grenade, check_net_los, check_net_overdrive, check_net_defuse and check_net_claim are
# two-process tests (each needs a dedicated server): run tools/net_grenade.sh, tools/net_los.sh,
# tools/net_overdrive.sh, tools/net_defuse.sh and tools/net_claim.sh. check_net_spectate is the client
# half of tools/net_spectate.sh (#431; its own CI job), check_net_master and check_net_board those of tools/net_master.sh (#425, #426). check_net_draw and net_draw_server are the halves of tools/net_draw.sh (#588).
# check_net_hit measures the time from shot to hit sound: tools/net_hit.sh (#628).
# check_net_streaks, check_net_meteor and check_net_gravity are clients of the tools/net_*.sh of that name (#617, #619, #620).
# check_server_list needs a public server with the status port forwarded (#101), not a code bug.
SKIP=(net_jitter_probe stress_host_join _check_guns check_net_grenade check_net_los check_net_overdrive check_net_defuse check_net_claim check_server_list check_net_late_join net_late_join_server check_net_spectate check_net_master check_net_board check_net_draw net_draw_server check_net_streaks net_streaks_server check_net_meteor net_meteor_server check_net_gravity net_gravity_server check_net_killcam net_killcam_server check_net_hit net_hit_server)
# Known failing checks (reported, do not fail the run). Format: name
# Empty on purpose: a check that cannot pass where the runner lives belongs in SKIP with a reason,
# not in a list that teaches everyone to ignore the red.
KNOWN_FAIL=()
# Engine shutdown noise (leaks at exit) is not a test failure.
# "Pages in use exist at exit in PagedAllocator" hoort bij dezelfde afsluitruis: de engine meldt het
# na quit(), ook als de check zelf groen is.
IGNORE_RE="resources still in use at exit|were leaked at exit|ObjectDB instances|Pages in use exist at exit|Lambda capture at index [0-9]* was freed"
# Per-check timeout overrides (seconds).
declare -A SLOW=([check_bot_kit]=200 [check_new_guns]=200 [check_quay]=240 [check_skyline_walk]=240 [check_rooftops]=240 [check_foundry]=240 [check_townhouses]=240 [check_pickup_pads]=300 [check_defuse]=200 [check_defuse_bots]=300 [check_defuse_sites]=240)

in_list() { local x="$1"; shift; for y in "$@"; do [[ "$x" == "$y" ]] && return 0; done; return 1; }

LOG_DIR="$(mktemp -d)"
# The checks get their own user:// (settings.cfg, classes.cfg, ...). The menu saves every match choice
# the moment it changes, so a local run used to overwrite the player's own menu settings, and a check
# could pass or fail on what was saved there. Fresh per check: a check that plays without bots left
# "0 bots" behind for the next one. CHECK_KEEP_USER_DATA=1 skips it.
if [[ -z "${CHECK_KEEP_USER_DATA:-}" ]]; then
	USER_ROOT="$(mktemp -d)"
	trap 'rm -rf "$USER_ROOT"' EXIT
fi
declare -a RES
fail=0
run_one() { # name, args...  (a failing check is retried once; pass on retry = FLAKY)
	_run_once "$@"
	if [[ "$LAST" == FAIL ]]; then echo "retrying $1 ..."; RES=("${RES[@]:0:${#RES[@]}-1}"); fail=$PREV_FAIL; _run_once "$@"
		[[ "$LAST" == PASS ]] && RES[-1]="${RES[-1]/PASS       /FLAKY      }"; fi
}
_run_once() {
	local name="$1"; shift
	local log="$LOG_DIR/$name.log" t0=$SECONDS code
	local to="$TIMEOUT"; [[ -n "${SLOW[$name]:-}" ]] && to="${SLOW[$name]}"
	[[ -n "${USER_ROOT:-}" ]] && export XDG_DATA_HOME="$(mktemp -d "$USER_ROOT/XXXXXX")"
	timeout -k 10 "$to" "$GODOT" --headless --path . "$@" >"$log" 2>&1; code=$?
	local why=""
	if (( code == 124 )); then why="timeout ${to}s"
	elif (( code != 0 )); then why="exit $code"
	elif grep -qE "CHECK[^a-z]*(FAIL|FAILED)" "$log"; then why="$(grep -m1 -E 'CHECK[^a-z]*(FAIL|FAILED)' "$log" | cut -c1-120)"
	elif grep -E "SCRIPT ERROR|ERROR:" "$log" | grep -qvE "$IGNORE_RE"; then why="$(grep -E 'SCRIPT ERROR|ERROR:' "$log" | grep -vE "$IGNORE_RE" | head -1 | cut -c1-120)"; fi
	local dt=$((SECONDS - t0)) st=PASS; PREV_FAIL=$fail
	if [[ -n "$why" ]]; then
		if in_list "$name" "${KNOWN_FAIL[@]}"; then st=KNOWN_FAIL; else st=FAIL; fail=1; fi
		echo "---- $name output (tail) ----"; tail -n 15 "$log"
	fi
	RES+=("$(printf '%-11s %-24s %4ss %s' "$st" "$name" "$dt" "$why")")
	echo "$st $name (${dt}s)"; LAST=$st
}

start=$SECONDS
run_one import --import
for f in tools/check_*.gd; do
	name="$(basename "$f" .gd)"
	[[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && continue
	in_list "$name" "${SKIP[@]}" && { RES+=("$(printf '%-11s %s' SKIP "$name")"); continue; }
	if [[ -f "tools/$name.tscn" ]]; then run_one "$name" "res://tools/$name.tscn"
	elif grep -q '^extends SceneTree' "$f"; then run_one "$name" -s "res://$f"
	else RES+=("$(printf '%-11s %s (no scene, not a SceneTree script)' SKIP "$name")"); fi
done

echo; echo "===== Summary ($((SECONDS - start))s, logs: $LOG_DIR) ====="
printf '%s\n' "${RES[@]}"
exit $fail
