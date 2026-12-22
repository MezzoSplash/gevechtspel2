class_name RpcGuard
extends RefCounted
## #457 step 3: the one place where a client → server RPC checks what it was given, before it touches
## the match. Every `@rpc("any_peer")` handler in shared/game.gd calls one of these first. The
## decisions are pure logic (no network, no GameState), so tools/check_rpc_validation.gd can prove both
## directions: a normal client passes, an absurd value does not.
##
## What this does NOT replace: the checks that need the match (is the sender the pawn's owner, is the
## gun in their class, is the fire rate respected). Those already live in Combat, Throwables, Streaks
## and Lobby and stay there — this is only the argument and frequency layer on top.

## A number the client sent must be a real number. NaN and ±INF slip through every clamp and every
## comparison (`NaN < x` is false), so a NaN direction used to pass `length_squared() < 0.0001` and
## reach the physics. Finite or refused.
static func finite(f: float) -> bool:
	return is_finite(f)


static func finite_vec(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


## Every float and every component of every Vector3 in `values` is finite.
static func finite_args(values: Array) -> bool:
	for v in values:
		if v is Vector3:
			if not finite_vec(v):
				return false
		elif v is float or v is int:
			if not finite(float(v)):
				return false
		else:
			return false
	return true


## A unit-ish axis a client steers with: unchanged inside [-1, 1], clamped outside, NaN becomes 0.
static func safe_unit(f: float) -> float:
	return 0.0 if not is_finite(f) else clampf(f, -1.0, 1.0)


## An angle a client sent: clamped to one turn and never NaN.
static func safe_angle(f: float) -> float:
	return 0.0 if not is_finite(f) else clampf(f, -PI, PI)


## A client-supplied id string (weapon id and the like): no control characters, at most `max_len`.
## The same idea as NetLog.safe, but here the value is compared against the loadout, not written to a log.
static func sane_id(s: String, max_len: int = 32) -> bool:
	if s.length() == 0 or s.length() > max_len:
		return false
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 0x20 or c == 0x7f:
			return false
	return true


## A client-supplied list (a killstreak pick) arrives as an Array or PackedStringArray with at most
## `max_items` entries. A huge array would cost the server CPU before StreakDefs.sanitize sees it.
static func sane_list(raw: Variant, max_items: int = 32) -> bool:
	if raw is Array:
		return raw.size() <= max_items
	if raw is PackedStringArray:
		return raw.size() <= max_items
	return false


const CHAT_PER_SEC := 4.0
const CHAT_BURST := 8.0
const NAME_PER_SEC := 1.0
const NAME_BURST := 4.0
const TEAM_PER_SEC := 2.0
const TEAM_BURST := 6.0
const STREAK_PER_SEC := 4.0
const STREAK_BURST := 8.0
## #576. Far above what hands can do: a mouse wheel spun hard gives a few dozen switches in a second.
const SWITCH_PER_SEC := 12.0
const SWITCH_BURST := 24.0
const RELOAD_PER_SEC := 8.0
const RELOAD_BURST := 16.0
const PICK_PER_SEC := 5.0 # the killstreak pick in the menu; the player must get an answer to the last one
const PICK_BURST := 20.0
const FOLLOW_PER_SEC := 6.0 # #431: een kijker kiest wie hij volgt (Spectator.request_follow)
const FOLLOW_BURST := 12.0


## Token bucket per peer and per budget name: `burst` tokens to start, refilled at `per_sec`, one token
## per accepted call. False means: drop this RPC, say nothing back. Pure, with `now_s` passed in, so the
## check can run a clock and no test has to sleep.
static func allow(budgets: Dictionary, peer: int, name: StringName, per_sec: float, burst: float, now_s: float) -> bool:
	if peer <= 0:
		return false
	var per: Dictionary = budgets.get(peer, {})
	budgets[peer] = per
	var state: Array = per.get(name, [burst, now_s])
	var tokens := minf(float(state[0]) + maxf(now_s - float(state[1]), 0.0) * per_sec, burst)
	if tokens < 1.0:
		per[name] = [tokens, now_s]
		return false
	per[name] = [tokens - 1.0, now_s]
	return true


## A peer left: its budget goes with it, so the dictionary does not grow with every visitor.
static func forget(budgets: Dictionary, peer: int) -> void:
	budgets.erase(peer)
