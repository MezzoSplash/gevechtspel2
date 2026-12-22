extends Node
## Client half of the #141 correction test. Start a dedicated server first:
##   godot --headless -- --server --master-server none --port 7799 --map quay --mode ffa --bots 0
##   godot --headless res://tools/check_net_claim.tscn
## Three phases:
##   1. standing still is not a crime: no correction;
##   2. ONE 40 m jump, then two seconds of normal walking: exactly one correction, and it glides (no
##      cut). A second correction inside the glide would turn the soft correction into a snap, so this
##      is the property under test;
##   3. two jumps inside a second: the repeat rule cuts.
## The server writes one `[net] … correction peer=N` line per correction it sends; tools/net_claim.sh
## compares that count with what the client saw.

var _fails := 0
## #141: the client's own view, sampled every 100 ms. Only printed when a phase fails: a failure log
## without the trajectory says nothing about where a 70 m desync came from.
var _pos_trace: PackedStringArray = []
var _trace_t0 := 0



## #141: the shell script picks a free port for this run (`-- port=NNNN`), so two net checks can run at
## the same time without ever meeting on one port.
func _port(default_port: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			return int(a.substr(5))
	return default_port

func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		_fails += 1


## Normal movement: a walking speed, well inside the claim budget, so the server accepts it.
func _walk(me: Player, secs: float) -> void:
	var dir := Vector3(1.0, 0.0, 0.3).normalized() * 4.0
	var left := secs
	while left > 0.0:
		await get_tree().create_timer(0.05).timeout
		left -= 0.05
		me.velocity = Vector3(dir.x, me.velocity.y, dir.z)


func _sample(me: Player) -> void:
	while is_instance_valid(me):
		await get_tree().create_timer(0.1).timeout
		_pos_trace.append("  [pos] t=%5.1fs pos=(%.1f, %.1f, %.1f) corr=%d hard=%d" % [
			float(Time.get_ticks_msec() - _trace_t0) / 1000.0,
			me.position.x, me.position.y, me.position.z, me.corrections, me.hard_corrections])


func _ready() -> void:
	_trace_t0 = Time.get_ticks_msec()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("127.0.0.1")
	menu.set_host_port(_port(7799))
	menu.connect_pressed.emit()
	var me: Player = null
	for _i in 200:
		await get_tree().create_timer(0.1).timeout
		me = Game.player_for_peer(multiplayer.get_unique_id())
		if me and not me.is_dead and not Game.play_locked():
			break
	if me == null:
		print("NET CLAIM CHECK FAILED (no pawn)")
		get_tree().quit(1)
		return
	_sample(me) # fire and forget: fills _pos_trace for a failure report
	# #141: wait for the round itself. A round-start respawn in the middle of a phase used to be
	# measured as movement (the 66 m cheat-clock report): the pawn must be alive and playing.
	# #141: wait for the SERVER's own "Round started!" (a reliable RPC), not for a client flag: on a
	# starved client the freeze flag drops before the server has started the round, and phase 1 then ran
	# during "Get ready" and counted the round-start correction as an idle one.
	var sig_from := Game.round_started_ms
	for _i in 600: # up to 30 s
		await get_tree().create_timer(0.05).timeout
		if Game.round_started_ms > sig_from:
			break
	# ... and a full second with no correction and no respawn after that signal.
	var quiet_from_c := me.corrections
	for _i in 20:
		await get_tree().create_timer(0.05).timeout
	_ok(me.corrections == quiet_from_c,
		"one quiet second after the round start (%d corrections)" % (me.corrections - quiet_from_c))
	_ok(not me.is_dead and not Game.play_locked(), "the round is running before the phases start")
	await _settle(me, "before phase 1")

	# #141: the server counts accepted metres per peer for its whole session, so the flood gets its own
	# pass (GSP_CLAIM_FLOOD_ONLY): then that peer's total IS the flood, and net_claim.sh can hold it
	# against cap x time.
	# #141 phase 5 as its own pass, for the same reason as the flood: the server counts accepted
	# metres per peer for the whole session, so the cheat-clock must be alone in that session.
	if OS.has_environment("GSP_CLAIM_CHEAT_ONLY"):
		await _cheat(me)
		print("CORRECTIONS total=%d hard=%d" % [me.corrections, me.hard_corrections])
		print("NET CLAIM CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
		get_tree().quit(0 if _fails == 0 else 1)
		return

	if OS.has_environment("GSP_CLAIM_FLOOD_ONLY"):
		await _flood(me)
		print("CORRECTIONS total=%d hard=%d" % [me.corrections, me.hard_corrections])
		print("NET CLAIM CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
		get_tree().quit(0 if _fails == 0 else 1)
		return

	# Phase 1: standing still is not a crime.
	var c0 := me.corrections
	await get_tree().create_timer(2.0).timeout
	_ok(me.corrections - c0 == 0, "two idle seconds cost no correction (%d)" % (me.corrections - c0))
	_ok(not me.is_dead, "no respawn during phase 1")
	await _settle(me, "before phase 2")

	# Phase 2: one claim the pawn could not have reached, then normal movement for two seconds.
	var home := me.position
	var c1 := me.corrections
	var h1 := me.hard_corrections
	me.position = home + _safe_dir(me, home, 40.0, "phase 2")
	# Standing still is the "normal two seconds": walking from here took the body off the platform, and
	# the phases after it then ran from a pawn that had fallen and respawned elsewhere.
	await get_tree().create_timer(2.0).timeout
	var got := me.corrections - c1
	var cuts := me.hard_corrections - h1
	_ok(got == 1, "one 40 m claim gives exactly one correction (%d)" % got)
	_ok(cuts == 0, "and it glides, it does not cut (%d cuts)" % cuts)
	_ok(not me.is_dead, "no respawn during phase 2")
	await _settle(me, "before phase 3")
	_ok(me.position.distance_to(home) < 25.0,
		"the body ends up near the server's copy (%.1f m)" % me.position.distance_to(home))

	# Phase 3: two claims inside a second. The repeat rule cuts the second one.
	var c2 := me.corrections
	var h2 := me.hard_corrections
	# The same impossible point twice: that is the repeat the rule must refuse. Going back to the copy
	# would be a 0 m claim the server accepts, and +80 m would be a 40 m jump from wherever the body
	# ended up — neither tests the repeat.
	var cheat_at: Vector3 = me.position + _safe_dir(me, me.position, 40.0, "phase 3")
	me.position = cheat_at
	# 0,65 s: still inside the same second, but past NET_CORRECTION_QUIET_MS (600 ms). At 0,35 s the
	# server's own quiet window suppressed the second correction, so the phase counted one instead of two.
	await get_tree().create_timer(0.65).timeout
	me.position = cheat_at
	await get_tree().create_timer(1.2).timeout
	var repeat := me.corrections - c2
	var repeat_cuts := me.hard_corrections - h2
	_ok(repeat >= 2, "two claims inside a second are both refused (%d)" % repeat)
	_ok(repeat_cuts >= 1, "the repeat is a cut, not a glide (%d cuts)" % repeat_cuts)
	_ok(not me.is_dead, "no respawn during phase 3 (body at %.1f, %.1f, %.1f)" % [me.position.x, me.position.y, me.position.z])

	if _fails > 0:
		print("-- client position every 100 ms (the run that failed) --")
		for line in _pos_trace:
			print(line)
	print("CORRECTIONS total=%d hard=%d" % [me.corrections, me.hard_corrections])
	print("NET CLAIM CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


## Phase 6 (also its own pass): 100 claims per second at twice the cap (#141). The point is not the
## number of corrections — the quiet window decides that — but how far the SERVER's copy moves, which
## the server logs as `claim_accepted peer=N metres=X` at leave.
func _flood(me: Player) -> void:
	var cap := me.claim_h_cap()
	var flood_from := me.position
	# A flood of exactly two seconds of REAL time: a fixed 200 x 10 ms loop runs 2,3-3,3 s on this
	# machine (timers fire on frame boundaries), which made the bound wrong instead of the bucket.
	var t0 := Time.get_ticks_msec()
	var claims := 0
	while Time.get_ticks_msec() - t0 < 2000:
		await get_tree().create_timer(0.01).timeout
		me.position = me.position + Vector3(cap * 0.02, 0.0, 0.0)
		claims += 1
	var secs := float(Time.get_ticks_msec() - t0) / 1000.0
	await get_tree().create_timer(0.8).timeout
	print("FLOOD secs=%.2f cap=%.2f claimed=%.1f kept=%.1f peer=%d" % [secs, cap, cap * 0.02 * float(claims), flood_from.distance_to(me.position), me.peer_id])


## #141 phase 5 as its own pass: the client inflates its own clock and claims 13 m per packet. What
## counts is what the SERVER accepted — h and v apart, against cap x real duration + one bucket — not
## the body's distance, because a respawn or a fall counts in that.
func _cheat(me: Player) -> void:
	var cap := me.claim_h_cap()
	var t0 := Time.get_ticks_msec()
	for _i in 40: # 2 s at 20 Hz
		await get_tree().create_timer(0.05).timeout
		me._clock_cheat_ms += 500
		me.position = me.position + Vector3(13.0, 0.0, 0.0)
	var secs := float(Time.get_ticks_msec() - t0) / 1000.0
	await get_tree().create_timer(1.0).timeout
	print("CHEAT secs=%.2f cap=%.2f claimed=520.0 peer=%d" % [secs, cap, me.peer_id])


## #141: a phase may only start from a pawn the server agrees with — on the floor, not falling, and
## within half a metre of the server's copy — held for half a second. A claim made while the pawn is
## still dropping off the Quay spawn earns an extra correction, which then reads as a broken rule.
func _settle(me: Player, tag: String) -> void:
	var still := 0
	for _i in 600:
		await get_tree().create_timer(0.05).timeout
		if me.is_dead:
			still = 0
			continue
		# The client has no continuous server copy: `_net_target` is the target of the LAST correction and
		# goes stale the moment the pawn walks away from it. So accept either "within half a metre of that
		# target" (right after a correction) or "no correction for a second while standing still", which
		# is the same statement once the glide has finished.
		var since_corr := Time.get_ticks_msec() - me._corr_last_ms
		var at_copy := me.position.distance_to(me._net_target) < 0.5 or since_corr > 1000
		if me.is_on_floor() and absf(me.velocity.y) < 0.15 and at_copy:
			still += 1
			if still >= 10: # 0.5 s of all three at once
				return
		else:
			still = 0
	_ok(false, "%s: the pawn never settled (floor=%s vy=%.2f d=%.1f m)" % [tag, me.is_on_floor(), me.velocity.y, me.position.distance_to(me._net_target)])


## #141: a claim may not land over the edge — a pawn that falls afterwards fails phases that are about
## the rule, not about gravity. Pick a direction whose target has floor under it: towards the middle of
## the map first, then the four axes. No floor anywhere is a FAIL, not a silent skip.
func _safe_dir(_me: Player, from: Vector3, dist: float, tag: String) -> Vector3:
	var cands: Array[Vector3] = []
	var to_mid := Vector3.ZERO - from
	to_mid.y = 0.0
	if to_mid.length() > 0.5:
		cands.append(to_mid.normalized())
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		cands.append(d)
	var space: PhysicsDirectSpaceState3D = _me.get_world_3d().direct_space_state
	for c in cands:
		var target: Vector3 = from + c * dist
		var q := PhysicsRayQueryParameters3D.create(target + Vector3(0.0, 3.0, 0.0), target + Vector3(0.0, -25.0, 0.0))
		var hit: Dictionary = space.intersect_ray(q)
		# Any floor under the target counts, even 20 m lower: a pawn that lands in a pit still stands on
		# something. Only a target over the void (no hit at all) is refused.
		if not hit.is_empty() and float(hit["position"].y) > from.y - 20.0:
			return c * dist # the offset itself: a unit vector would be a 1 m claim the server accepts
	_ok(false, "no floor for %s" % tag)
	# Never fall back to a short hop: a claim under the bucket is accepted, so the phase would count
	# zero corrections for a rule it never tested.
	return Vector3(1, 0, 0) * maxf(dist, 25.0)
