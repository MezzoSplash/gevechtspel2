extends Node
## #141 headless: a refused claim corrects the body without cutting it. One correction glides over
## CORRECTION_GLIDE_S, a correction during the glide restarts it, a repeat after it is a hard cut,
## exactly on the server's copy (no overshoot, no leftover offset).
##   godot --headless --path . res://tools/check_position_correction.tscn   → "POSITION CORRECTION CHECK OK"
var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _spawn() -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.set_physics_process(false)
	add_child(p)
	p.peer_id = 7
	p.is_dead = false
	p.position = Vector3.ZERO
	return p


func _ready() -> void:
	# 1. One correction glides: the body is still where the client had it, then arrives on the copy.
	var p := _spawn()
	p.position = Vector3(2.0, 0.0, 0.0)
	var target := Vector3(0.0, 0.0, 0.0)
	p.apply_position_correction(target)
	_ok(p.position.distance_to(Vector3(2.0, 0.0, 0.0)) < 0.01,
		"one correction does not cut: the body stays where the client had it")
	_ok(p.corrections == 1, "the correction is counted (%d)" % p.corrections)
	p.velocity = Vector3(3.0, 0.0, -1.0)
	for _i in 25:
		p._tick_correction(0.01)
	_ok(p.position.distance_to(target) < 0.01, "after CORRECTION_GLIDE_S the body is on the server's copy")
	_ok(p.velocity.distance_to(Vector3(3.0, 0.0, -1.0)) < 0.01, "the glide leaves velocity alone (the sim keeps running)")
	_ok(p._corr_off == Vector3.ZERO and p._corr_left <= 0.0, "no offset is left behind")

	# 2. The glide is monotone: it never overshoots the copy on the way.
	var q := _spawn()
	q.position = Vector3(0.0, 0.0, 4.0)
	q.apply_position_correction(Vector3.ZERO)
	var prev := q.position.z
	var monotone := true
	var overshoot := false
	for _i in 25:
		q._tick_correction(0.01)
		if q.position.z > prev + 0.001:
			monotone = false
		if q.position.z < -0.001:
			overshoot = true
		prev = q.position.z
	_ok(monotone, "the glide only moves toward the copy")
	_ok(not overshoot, "the glide does not overshoot")

	# 3. A correction that lands while the glide is still running restarts the glide (#141): the client
	#    does not claim during a glide, so this is not a repeat offence and it must not become a cut.
	var r := _spawn()
	r.position = Vector3(5.0, 0.0, 0.0)
	r.apply_position_correction(Vector3(4.0, 0.0, 0.0))
	r._tick_correction(0.01) # the glide is running
	r.apply_position_correction(Vector3(1.0, 0.0, 0.0))
	_ok(r.position.distance_to(Vector3(1.0, 0.0, 0.0)) > 0.01,
		"a correction during the glide restarts the glide, it does not cut")
	_ok(r._corr_left > 0.0, "and the glide is running again")
	_ok(r.corrections == 2, "both corrections are counted")
	for _i in 25:
		r._tick_correction(0.01)
	_ok(r.position.distance_to(Vector3(1.0, 0.0, 0.0)) < 0.01, "the restarted glide still arrives on the copy")

	# 3b. A repeat after the glide finished is a cut: that one is a client claiming again.
	var r2 := _spawn()
	r2.position = Vector3(5.0, 0.0, 0.0)
	r2.apply_position_correction(Vector3(4.0, 0.0, 0.0))
	for _i in 25:
		r2._tick_correction(0.01)
	r2.apply_position_correction(Vector3(1.0, 0.0, 0.0))
	_ok(r2.position.distance_to(Vector3(1.0, 0.0, 0.0)) < 0.01,
		"a repeat after the glide is a hard cut")

	# 4. Once the window has passed, a correction glides again.
	var s := _spawn()
	s.position = Vector3(5.0, 0.0, 0.0)
	s.apply_position_correction(Vector3(4.5, 0.0, 0.0))
	s._corr_last_ms = Time.get_ticks_msec() - Player.CORRECTION_SNAP_MS - 50
	s.apply_position_correction(Vector3(1.0, 0.0, 0.0))
	_ok(s.position.distance_to(Vector3(5.0, 0.0, 0.0)) < 0.01,
		"after the window a correction glides again instead of cutting")
	for _i in 25:
		s._tick_correction(0.01)
	_ok(s.position.distance_to(Vector3(1.0, 0.0, 0.0)) < 0.01, "and it still arrives on the copy")

	# 5. A dead pawn cuts: that is a respawn, not a desync.
	var d := _spawn()
	d.position = Vector3(9.0, 0.0, 9.0)
	d.is_dead = true
	d.apply_position_correction(Vector3(1.0, 0.0, 1.0))
	_ok(d.position.distance_to(Vector3(1.0, 0.0, 1.0)) < 0.01, "a dead pawn takes the copy at once")

	# 6. A glide step larger than the glide itself still lands exactly on the copy.
	var w := _spawn()
	w.position = Vector3(0.0, 0.0, 3.0)
	w.apply_position_correction(Vector3.ZERO)
	w._tick_correction(0.5)
	_ok(w.position.distance_to(Vector3.ZERO) < 0.01, "one frame longer than the glide lands on the copy")

	print("POSITION CORRECTION CHECK ", "OK" if fails == 0 else "FAILED (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
