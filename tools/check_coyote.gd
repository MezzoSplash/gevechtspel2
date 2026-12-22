extends "res://tools/_check_base.gd"
## #593 headless: a jump pressed just after walking off an edge still works, for about 0.1 s, and nothing
## else gets a jump in the air. A real pawn sprints off a platform in the sky, through the real keys, and
## presses jump a set number of ticks after the last tick on the floor. No second jump after its own jump,
## none off a surf ramp, a wall, a dive or a push up; a slide off the edge still jumps as a dive.
##   godot --headless res://tools/check_coyote.tscn

const EDGE := Vector3(100, 300, 0) # the platform ends here, going +Z
const KEYS := ["sprint", "move_forward", "crouch", "jump", "move_left", "move_right"]
const UP_V := 4.0 # m/s: faster up than this right after the press is a jump

var me: Player

signal ticked


## Keys are pressed after the pawn's tick, as real input is, so a press counts in the next tick.
func _physics_process(_delta: float) -> void:
	ticked.emit()


func _box(top: Vector3, size: Vector3, roll: float = 0.0) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var s := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	s.shape = sh
	b.add_child(s)
	get_tree().root.add_child(b)
	b.rotation.z = deg_to_rad(roll)
	b.global_position = top - b.global_transform.basis.y * 0.5


func _frames(n: int) -> void:
	for i in n:
		await ticked


func _release_all() -> void:
	for a: String in KEYS:
		Input.action_release(a)


## Sprinting toward the edge from `back` metres before it, at `x` metres beside the middle.
func _run_up(back: float = 5.0, x: float = 0.0) -> void:
	_release_all()
	await _frames(2)
	me._reset_style_track()
	me._sliding = false
	me.crouch = 0.0
	me.rotation.y = PI
	me._yaw = PI
	me.global_position = EDGE + Vector3(x, 0.02, -back)
	me.velocity = Vector3(0, 0, Player.SPRINT_SPEED)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _frames(3)


func _leave_floor() -> void:
	for i in 120:
		if not me.is_on_floor():
			return
		await _frames(1)


## Presses jump and returns the fastest upward speed in the next three ticks.
func _press() -> float:
	Input.action_press("jump")
	var vy := -100.0
	for i in 3:
		await _frames(1)
		vy = maxf(vy, me.velocity.y)
	Input.action_release("jump")
	return vy


func _window() -> void:
	# _leave_floor returns after the first tick in the air; the press lands one tick later.
	for late in [0, 3, 8, 15]:
		await _run_up()
		await _leave_floor()
		await _frames(late)
		var vy := await _press()
		if late <= 3:
			_ok(vy > UP_V, "jump %d ms after the edge works (%.1f m/s up)" % [roundi((late + 1) * 1000.0 / 60.0), vy])
			_ok(Vector2(me.velocity.x, me.velocity.z).length() > Player.SPRINT_SPEED - 0.5, "at sprint speed")
		else:
			_ok(vy <= 0.0, "jump %d ms after the edge does not" % roundi((late + 1) * 1000.0 / 60.0))


func _no_double() -> void:
	# The own jump, on the platform and over the edge: no second one in the air, at any tick.
	for wait in [1, 2, 4]:
		await _run_up(12.0)
		var first := await _press()
		await _frames(wait)
		var before := me.velocity.y
		var again := await _press()
		_ok(first > UP_V and again <= before, "no second jump %d ticks after the own jump" % (wait + 3))
	await _run_up()
	await _leave_floor()
	var late := await _press()
	await _frames(2)
	var falling := me.velocity.y
	var twice := await _press()
	_ok(late > UP_V and twice <= falling, "and none after a late jump either")


func _not_from() -> void:
	# A push up (a blast) off the edge.
	await _run_up()
	await _leave_floor()
	me.add_knockback(Vector3(0, 2.0, 0))
	await _frames(1)
	_ok(await _press() < 2.0, "no jump after a blast took over")
	# Off the edge onto a surf ramp.
	await _run_up(5.0, 20.0)
	var surfed := false
	for i in 60:
		await _frames(1)
		if me._surf_t > 0.0:
			surfed = true
			break
	var vy := await _press()
	_ok(surfed and vy < 1.0, "no jump off a surf ramp right after the edge (%.1f m/s)" % vy)
	# A dive from the edge.
	await _run_up()
	await _leave_floor()
	Input.action_press("crouch")
	await _frames(1)
	_ok(me.is_diving(), "crouch just after the edge is the dive")
	var top := me.velocity.y
	_ok(await _press() <= top, "and a dive cannot jump")
	# Past a wall beside the edge: the wall jump, which pushes away from the wall.
	await _run_up(5.0, -20.0)
	for i in 60:
		await _frames(1)
		if me.is_wallrunning():
			break
	_ok(me.is_wallrunning(), "the wall beside the edge starts a wallrun")
	await _press()
	_ok(absf(me.velocity.x) > 2.0 and me._coyote_t <= 0.0, "and the jump there is the wall jump (%.1f m/s sideways)" % me.velocity.x)
	# A respawn does not hand out a jump.
	await _run_up()
	await _leave_floor()
	me._reset_style_track()
	_ok(await _press() <= 0.0, "a fresh life in the air starts without one")


func _slide_off() -> void:
	await _run_up(2.2)
	Input.action_press("crouch")
	await _frames(2)
	_ok(me.is_sliding(), "sliding toward the edge")
	await _leave_floor()
	await _frames(1)
	Input.action_press("jump")
	await _frames(1)
	_ok(me.is_diving(), "a slide off the edge and a late jump is still the dive")


func _ready() -> void:
	process_physics_priority = 1000
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_match_choice(&"quay", Game.MODE_FFA)
	Game.bot_count = 0
	for b in menu._bot_boxes:
		b.value = 0
	menu.play_local_pressed.emit()
	for i in 300:
		await get_tree().create_timer(0.1).timeout
		me = Game.player_for_peer(multiplayer.get_unique_id())
		if me and not Game.play_locked() and Game._round_active:
			break
	_ok(me != null and Game._round_active, "round running")
	if me == null:
		finish()
		return
	me._spawn_protect = 999.0
	if main.class_select != null and main.class_select.is_open():
		main.class_select.close_silently()
	Game.pause_open = false
	_box(EDGE + Vector3(0, 0, -20), Vector3(60, 1, 40))
	# Just past the edge a 55 degree ramp runs along at x + 20, and a wall at x - 20.
	_box(EDGE + Vector3(20.1, 0, 10.6), Vector3(10, 1, 20), 55.0)
	_box(EDGE + Vector3(-20.9, 0, 10), Vector3(1, 20, 40))
	await _frames(4)
	await _window()
	await _no_double()
	await _not_from()
	await _slide_off()
	_release_all()
	print("COYOTE CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()
