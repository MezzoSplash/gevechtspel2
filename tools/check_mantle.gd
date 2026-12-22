extends "res://tools/_check_base.gd"
## #593 headless: a jump that ends just under an edge pulls the pawn up and over it, without a snap and
## with its speed kept. Only while pushing at the wall, only with room to stand or crouch on top, never
## off a surf ramp, never instead of a wallrun or a jump that makes it by itself, and not in a
## fast fall. A real pawn, through the real keys.
##   godot --headless res://tools/check_mantle.tscn

const O := Vector3(0, 300, 0) # the test floor; every case has its own lane along x
const KEYS := ["sprint", "move_forward", "crouch", "jump", "move_left", "move_right"]
const STEP_MAX := 0.45 # m a tick: the server's claim rule allows 25 m/s sideways and 45 m/s up

var me: Player
var biggest := 0.0 # the largest move in one tick of the last run
var ran_wall := false
var slowest_over := 0.0 # horizontal speed on the first tick on top

signal ticked


## Keys are pressed after the pawn's tick, as real input is, so a press counts in the next tick.
func _physics_process(_delta: float) -> void:
	ticked.emit()


func _box(top: Vector3, size: Vector3, tilt: float = 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var s := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	s.shape = sh
	b.add_child(s)
	add_child(b)
	b.rotation.x = deg_to_rad(tilt)
	b.global_position = top - b.global_transform.basis.y * size.y * 0.5
	return b


func _ticks(n: int) -> void:
	for i in n:
		await ticked


func _release() -> void:
	for a: String in KEYS:
		Input.action_release(a)


## Stands `back` m before the wall at z = 0 of lane `x`, looking at it (+Z), turned by `turn` degrees, on
## a floor `up` m high.
func _place(x: float, back: float, speed: float, turn: float = 0.0, up: float = 0.0) -> void:
	_release()
	await _ticks(2)
	me._reset_style_track()
	me._sliding = false
	me.crouch = 0.0
	me._yaw = PI + deg_to_rad(turn)
	me.rotation.y = me._yaw
	me.global_position = O + Vector3(x, up + 0.02, -back)
	me.velocity = -me.global_transform.basis.z * speed
	if speed > 8.0:
		Input.action_press("sprint")
	if speed > 0.0:
		Input.action_press("move_forward")
	await _ticks(2)


## Jumps and follows the pawn until it stands on something. Returns the height it stands at.
func _jump(limit: int = 90) -> float:
	Input.action_press("jump")
	biggest = 0.0
	ran_wall = false
	var prev := me.global_position
	for i in limit:
		await ticked
		biggest = maxf(biggest, me.global_position.distance_to(prev))
		prev = me.global_position
		ran_wall = ran_wall or me.is_wallrunning()
		if i > 3 and me.is_on_floor():
			break
	Input.action_release("jump")
	slowest_over = Vector2(me.velocity.x, me.velocity.z).length()
	return me.global_position.y - O.y


func _heights() -> void:
	for i in 4:
		var h: float = [1.55, 1.7, 1.85, 2.2][i]
		_box(O + Vector3(i * 6.0, h, 6.0), Vector3(5, h, 12))
		for speed: float in [Player.SPRINT_SPEED, Player.WALK_SPEED]:
			await _place(i * 6.0, 3.0 if speed > 8.0 else 2.0, speed)
			var y := await _jump()
			var how := "a sprint" if speed > 8.0 else "a walk"
			if h > 2.0:
				_ok(y < 0.1 and me._mantle.count == 0, "%.2f m is too high, also from %s" % [h, how])
				continue
			_ok(absf(y - h) < 0.1 and me._mantle.count == 1, "jump from %s pulls up on %.2f m (stands at %.2f)" % [how, h, y])
			_ok(slowest_over > speed * 0.85, "keeps its speed (%.1f of %.1f m/s)" % [slowest_over, speed])
			_ok(biggest < STEP_MAX, "no snap: at most %.2f m in a tick" % biggest)
	await _place(6.0, 0.6, 0.0)
	Input.action_press("move_forward")
	var up := await _jump()
	_ok(absf(up - 1.7) < 0.1, "a jump on the spot against the wall gets on it too (%.2f)" % up)


func _not_needed() -> void:
	_box(O + Vector3(30, 1.0, 6), Vector3(5, 1.0, 12))
	await _place(30, 4.0, Player.SPRINT_SPEED)
	var y := await _jump()
	_ok(absf(y - 1.0) < 0.1 and me._mantle.count == 0, "a jump that makes it by itself is left alone")


func _keys() -> void:
	# Lane 1 again: forward let go, or back held, just before the wall.
	for key: String in ["", "move_left"]:
		await _place(6.0, 3.0, Player.SPRINT_SPEED)
		Input.action_press("jump")
		await _ticks(8)
		Input.action_release("move_forward")
		if key != "":
			Input.action_press(key)
		var y := await _jump()
		_ok(y < 0.1 and me._mantle.count == 0, "no pull-up %s" % ("without forward" if key == "" else "on strafe alone"))
	# Facing away: the back is against the wall.
	await _place(6.0, 0.6, 0.0, 180.0)
	Input.action_press("move_forward")
	_ok(await _jump() < 0.1 and me._mantle.count == 0, "none with the back to the wall")


func _room() -> void:
	for i in 2:
		var x := 36.0 + i * 6.0
		_box(O + Vector3(x, 1.7, 6), Vector3(5, 1.7, 12))
		var gap: float = [1.3, 0.7][i]
		_box(O + Vector3(x, 1.7 + gap + 1.0, 6), Vector3(5, 1.0, 12))
		await _place(x, 3.0, Player.SPRINT_SPEED)
		var y := await _jump()
		if i == 0:
			_ok(absf(y - 1.7) < 0.1 and me.crouch > 0.9, "1.3 m of room: goes in crouched (%.2f, crouch %.1f)" % [y, me.crouch])
			await _ticks(20)
			_ok(me.crouch > 0.9 and me.global_position.y > O.y + 1.6, "and stays down under the ceiling")
		else:
			_ok(y < 0.1 and me._mantle.count == 0, "0.7 m of room: no pull-up")
	# A wall on top of the edge, a little back: no floor to stand on.
	_box(O + Vector3(48, 1.85, 6), Vector3(5, 1.85, 12))
	_box(O + Vector3(48, 5.0, 6.3), Vector3(5, 3.15, 12))
	await _place(48, 3.0, Player.SPRINT_SPEED)
	var y3 := await _jump()
	_ok(y3 < 0.1 and me._mantle.count == 0, "a 0.3 m ledge in a high wall: no pull-up (%.2f, %d)" % [y3, me._mantle.count])


func _wallrun() -> void:
	# A long wall with its top in reach, met at 25 degrees: the wallrun, not the edge.
	_box(O + Vector3(-60, 1.9, 6), Vector3(80, 1.9, 12))
	await _place(-60, 1.6, Player.SPRINT_SPEED, 65.0)
	await _jump(40)
	_ok(ran_wall and me._mantle.count == 0, "along the wall it is a wallrun (ran %s, pulled up %d)" % [ran_wall, me._mantle.count])
	await _place(-60, 3.0, Player.SPRINT_SPEED, 15.0)
	var y := await _jump()
	_ok(not ran_wall and absf(y - 1.9) < 0.1, "nearly straight at it, it is the pull-up (%.2f)" % y)


func _slopes_and_falls() -> void:
	# A 57 degree surf ramp whose top edge is in reach.
	_box(O + Vector3(60, 1.8, 2.72), Vector3(5, 1.0, 6))
	_box(O + Vector3(60, 0.9, -0.9), Vector3(5, 1.0, 2.2), -57.0)
	await _place(60, 4.5, Player.SPRINT_SPEED)
	await _jump(30)
	_ok(me._mantle.count == 0, "a surf ramp is surfed, not climbed (at %s)" % (me.global_position - O))
	# Falling along the wall of lane 1, pushing at it, slow and fast; under the round part of the foot.
	for fall: float in [2.0, 9.0]:
		await _place(6.0, 0.42, 0.0)
		me.global_position.y = O.y + 1.7 - (0.2 if fall < 6.0 else 0.41)
		me.velocity = Vector3(0, -fall, 1.0)
		Input.action_press("move_forward")
		await _ticks(30)
		if fall < Mantle.FALL_MAX:
			_ok(me._mantle.count == 1, "slipping down slowly just under an edge still grabs it")
		else:
			_ok(me._mantle.count == 0 and me.global_position.y < O.y + 0.1, "a fast fall past an edge does not")


func _takeover() -> void:
	# A blast while climbing wins.
	await _place(12.0, 3.0, Player.SPRINT_SPEED)
	Input.action_press("jump")
	for i in 60:
		await ticked
		if me._mantle.left > 0.0:
			break
	_ok(me._mantle.left > 0.0, "climbing")
	me.add_knockback(Vector3(0, 2, -12))
	await _ticks(3)
	_ok(me._mantle.left <= 0.0 and me.velocity.z < -3.0, "a blast throws the pawn off the wall (%.1f m/s)" % me.velocity.z)


## A slide off a 1 m floor, over a gap, against a wall whose top is a little higher than that floor.
func _off_a_slide() -> void:
	_box(O + Vector3(75, 1.0, -11.2), Vector3(5, 1.0, 20)) # ends 1.2 m before the wall
	_box(O + Vector3(75, 1.3, 6), Vector3(5, 1.3, 12))
	await _place(75, 5.0, 0.0, 0.0, 1.0)
	await _ticks(60) # the blast of the case before is over
	for late_jump: bool in [false, true]:
		await _place(75, 5.0, Player.SPRINT_SPEED, 0.0, 1.0)
		Input.action_press("crouch")
		await _ticks(2)
		_ok(me.is_sliding(), "sliding toward the gap")
		var prev := me.global_position
		var dived := false
		var climbed_in_dive := false
		var fell := 0.0 # m/s down on the first tick off the edge
		biggest = 0.0
		for i in 90:
			await ticked
			biggest = maxf(biggest, me.global_position.distance_to(prev))
			prev = me.global_position
			dived = dived or me.is_diving()
			climbed_in_dive = climbed_in_dive or (me.is_diving() and me._mantle.left > 0.0)
			if fell == 0.0 and not me.is_on_floor():
				fell = -me.velocity.y
			if late_jump and not me.is_on_floor():
				Input.action_press("jump")
			if me.global_position.z > O.z + 1.0 and me.is_on_floor():
				break
		var at := me.global_position - O
		_ok(absf(at.y - 1.3) < 0.1 and at.z > 0.5, "a slide off an edge%s ends on the next one (%.2f)" % [" and a late jump" if late_jump else "", at.y])
		_ok(biggest < STEP_MAX, "without a snap: at most %.2f m in a tick" % biggest)
		if late_jump:
			_ok(dived and me._mantle.count == 0 and not climbed_in_dive, "the late jump is the dive, not a pull-up")
		else:
			_ok(fell < 1.0, "leaves the flat edge level, not pushed down (%.1f m/s)" % fell)
			_ok(not dived and me._mantle.count == 1, "no jump: one pull-up (%d), no dive" % me._mantle.count)
		_release()
		await _ticks(30)
		_ok(me.crouch < 0.1 and not me.is_sliding(), "and stands up again when crouch is let go")


func _ready() -> void:
	process_physics_priority = 1000
	_box(O, Vector3(300, 1, 60))
	me = (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	me.peer_id = 1
	me.position = O + Vector3(0, 0.05, -5)
	me.add_to_group("player")
	add_child(me)
	Game.set("_round_active", true)
	await _ticks(20)
	await _heights()
	await _not_needed()
	await _keys()
	await _room()
	await _wallrun()
	await _slopes_and_falls()
	await _takeover()
	await _off_a_slide()
	_release()
	finish()
