extends Node
## #B1 headless: the server does not believe the position a client claims. A pawn may only be where it
## could have reached since the last accepted claim; anything further is refused (and the client gets
## one correction). Without this a modified client teleports and shoots from there.
##   godot --headless --path . res://tools/check_position_claim.tscn   → "POSITION CLAIM CHECK OK"
var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.set_physics_process(false)
	add_child(p)
	# A remote human: not this machine's pawn, and not a bot.
	p.peer_id = 7
	p.position = Vector3.ZERO
	p.is_dead = false
	p._net_pos_ms = Time.get_ticks_msec()

	# A normal snapshot step is accepted.
	p._accept_claim(Vector3(0.4, 0.0, 0.4))
	_ok(p.position.distance_to(Vector3(0.4, 0.0, 0.4)) < 0.01, "a 0.6 m step is accepted")

	# A teleport across the map is refused: the pawn stays where the server has it.
	p._accept_claim(Vector3(120.0, 0.0, 120.0))
	_ok(p.position.distance_to(Vector3(0.4, 0.0, 0.4)) < 0.01,
		"a 170 m teleport is refused (still at %.1f, %.1f)" % [p.position.x, p.position.z])

	# The budget cannot pile up into a slow teleport: a second claim right after is judged from the
	# refused one, not from the last accepted position.
	p._accept_claim(Vector3(0.4, 0.0, 0.4))
	p._accept_claim(Vector3(120.0, 0.0, 120.0))
	_ok(p.position.distance_to(Vector3(0.4, 0.0, 0.4)) < 0.01, "a second teleport is refused as well")

	# Fast but real: 18 m/s for half a second is accepted.
	p._net_pos_ms = Time.get_ticks_msec() - 500
	p._accept_claim(Vector3(0.4, 0.0, 9.4))
	_ok(p.position.distance_to(Vector3(0.4, 0.0, 9.4)) < 0.01, "9 m in half a second is accepted (18 m/s)")

	# Falling hard is fine, rising out of nowhere is not.
	var base := p.position
	p._net_pos_ms = Time.get_ticks_msec() - 200
	p._accept_claim(base + Vector3(0.0, -6.0, 0.0))
	_ok(p.position.distance_to(base + Vector3(0.0, -6.0, 0.0)) < 0.01, "a 6 m fall in 200 ms is accepted")
	var low := p.position
	p._net_pos_ms = Time.get_ticks_msec() - 200
	p._accept_claim(low + Vector3(0.0, 40.0, 0.0))
	_ok(p.position.distance_to(low) < 0.01, "a 40 m jump up in 200 ms is refused")

	# A dead pawn accepts anything: that is a respawn.
	p.is_dead = true
	p._accept_claim(Vector3(-40.0, 2.0, -40.0))
	_ok(p.position.distance_to(Vector3(-40.0, 2.0, -40.0)) < 0.01, "a dead pawn accepts a respawn position")
	p.is_dead = false

	# #141: a packet can arrive later than a newer one. Its stamp is older than the last claim we judged,
	# so it is not movement we judge — correcting it would pull a client back for a move it never made.
	p._claim_sent_ms = 5000
	var stale_at := p.position
	p._accept_claim(Vector3(50.0, 0.0, 50.0), 4000)
	_ok(p.position.distance_to(stale_at) < 0.01, "a packet older than the last claim is ignored")

	# #141: the sender's clock spaces the packets inside the real time that passed. 500 ms of real time,
	# a stamp 500 ms later, and 9 m of travel (18 m/s): accepted.
	p._claim_sent_ms = 10000
	p._net_pos_ms = Time.get_ticks_msec() - 500
	var via_stamp := p.position + Vector3(0.4, 0.0, 9.0)
	p._accept_claim(via_stamp, 10500)
	_ok(p.position.distance_to(via_stamp) < 0.01, "the sender's clock spaces packets inside the real time")

	# #141: but it may not run ahead of it. The same 9 m with a 500 ms stamp while only 33 ms of real
	# time passed is a speedhack: refused.
	p._claim_sent_ms = 20000
	p._net_pos_ms = Time.get_ticks_msec() - 33
	var before_cheat := p.position
	p._accept_claim(before_cheat + Vector3(9.0, 0.0, 0.0), 20500)
	_ok(p.position.distance_to(before_cheat) < 0.01, "a stamp that runs ahead of real time is refused")

	# A correction from the server is taken as the truth: it glides (#141), so the body arrives on the
	# server's copy within CORRECTION_GLIDE_S instead of jumping there.
	p.apply_position_correction(Vector3(3.0, 1.0, -3.0))
	for _i in 25:
		p._tick_correction(0.01)
	_ok(p.position.distance_to(Vector3(3.0, 1.0, -3.0)) < 0.01,
		"the server correction puts the pawn back on its copy")

	print("POSITION CLAIM CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
