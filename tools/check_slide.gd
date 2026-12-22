extends "res://tools/_check_base.gd"
## #592 headless: the slide is worth pressing. A real pawn sprints (or carries, or falls) and slides on
## test floors in the sky, through the real keys: flat ground, a 15 degree ramp down and up. Measures how
## long, how far and how fast, and asserts the shape: a flat slide lasts, ends around walking speed, steers
## a little, gains downhill and brakes uphill. And what it may not do: tapping crouch beats no sprint, the
## air dive keeps its press, slide + jump stays the dive, a carry is not braked.
##   godot --headless res://tools/check_slide.tscn

const FLAT := Vector3(100, 300, -100) # top centre of the flat test floor
const DOWN := Vector3(300, 300, -100)
const UP := Vector3(500, 300, -100)
const STEEP := Vector3(700, 300, -100)
const SLOPE := 15.0
const KEYS := ["sprint", "move_forward", "move_back", "crouch", "jump", "move_left", "move_right"]

var me: Player

signal ticked


## Keys are pressed after the pawn's tick, as real input is: a press then counts as "just pressed" in the
## next tick. Pressed from physics_frame it would be held one tick before that, a tick of crouch friction.
func _physics_process(_delta: float) -> void:
	ticked.emit()


## A 60 m wide, 240 m long floor whose top centre is `top`, pitched so +Z goes down by `deg`.
func _floor(top: Vector3, deg: float) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var s := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(60, 1, 240)
	s.shape = sh
	b.add_child(s)
	get_tree().root.add_child(b)
	b.rotation.x = deg_to_rad(deg)
	b.global_position = top - b.global_transform.basis.y * 0.5


func _frames(n: int) -> void:
	for i in n:
		await ticked


func _release_all() -> void:
	for a: String in KEYS:
		Input.action_release(a)


func _hspeed() -> float:
	return Vector2(me.velocity.x, me.velocity.z).length()


## Standing at `at`, facing +Z, every timer clear.
func _place(at: Vector3) -> void:
	_release_all()
	await _frames(2)
	me._reset_style_track()
	me._sliding = false
	me._diving = false
	me.crouch = 0.0
	me.velocity = Vector3.ZERO
	me.rotation.y = PI
	me._yaw = PI
	me.global_position = at + Vector3(0, 0.05, 0)
	await _frames(10)


## Sprint up to speed, then hold crouch. Returns [seconds, metres, end speed, top speed, degrees turned].
func _slide(at: Vector3, steer: String = "", limit: int = 180) -> Array:
	await _place(at)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _frames(45)
	var from := me.global_position
	Input.action_press("crouch")
	if steer != "":
		Input.action_press(steer)
	await _frames(1)
	var n := 0
	var top := 0.0
	var line := Vector3.ZERO
	while n < limit:
		await _frames(1)
		n += 1
		top = maxf(top, _hspeed())
		if not me.is_sliding():
			break
		line = Vector3(me.velocity.x, 0.0, me.velocity.z)
	var far := me.global_position.distance_to(from)
	var turned := rad_to_deg(absf(Vector3(0, 0, 1).signed_angle_to(line, Vector3.UP)))
	return [n / 60.0, far, line.length(), top, turned]


func _row(what: String, r: Array) -> void:
	print("  | %s | %.2f s | %.1f m | %.1f m/s | %.1f m/s |" % [what, r[0], r[1], r[2], r[3]])


func _shapes() -> void:
	print("  | slide | duration | distance | end speed | top speed |")
	var flat := await _slide(FLAT)
	_row("flat", flat)
	_ok(flat[0] >= 0.8 and flat[0] <= 1.05, "a flat slide from sprint lasts 0.8 to 1.0 s (%.2f)" % flat[0])
	_ok(flat[1] >= 8.0, "and covers real ground (%.1f m)" % flat[1])
	_ok(absf(flat[2] - Player.WALK_SPEED) < 0.6, "and ends around walking speed (%.1f m/s)" % flat[2])
	_ok(flat[3] > Player.SPRINT_SPEED + 0.5, "with a push at the start (top %.1f m/s)" % flat[3])
	var down := await _slide(DOWN)
	_row("15 deg down, 3 s", down)
	_ok(down[2] > Player.SPRINT_SPEED + 1.0, "downhill keeps going and gains speed (%.1f m/s)" % down[2])
	_ok(down[3] <= Player.CARRY_MAX + 0.1, "but never past CARRY_MAX (%.1f m/s)" % down[3])
	var up := await _slide(UP)
	_row("15 deg up", up)
	_ok(up[0] < flat[0] and up[1] < flat[1] * 0.8, "uphill brakes (%.2f s, %.1f m)" % [up[0], up[1]])
	var side := await _slide(FLAT, "move_right")
	_row("flat, steering", side)
	_ok(side[4] > 15.0 and side[4] < 60.0, "holding a side bends the slide a little (%.0f deg)" % side[4])
	_ok(absf(side[1] - flat[1]) < 1.5 and absf(side[2] - flat[2]) < 0.6, "without losing its speed")


## The floor snap used to lose a fast body on a ramp, at a tick that depended on the run-up.
func _ramp_grip() -> void:
	for run_up in [17, 46, 50]:
		await _place(STEEP)
		Input.action_press("sprint")
		Input.action_press("move_forward")
		await _frames(run_up)
		Input.action_press("crouch")
		var held := 0
		var honest := true
		for i in 60:
			var from := me.global_position
			await _frames(1)
			honest = honest and PawnNet.claim_reachable_delta(me, (me.global_position - from) * 60.0, 1.0)
			held += int(me.is_sliding() and me.is_on_floor())
		_ok(held == 60, "a slide keeps the floor for 1 s down 25 degrees, run-up %d ticks (%d of 60)" % [run_up, held])
		_ok(honest, "and the server's speed check allows every tick of it (%.1f m/s)" % _hspeed())


## Distance over 6 s of sprinting, tapping crouch every `every` frames (0 = never).
func _run_with_taps(every: int, hold: int) -> float:
	await _place(FLAT + Vector3(0, 0, -100))
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _frames(45)
	var z := me.global_position.z
	for i in 366:
		if every > 0 and i % every == 0:
			Input.action_press("crouch")
		elif every > 0 and i % every == hold:
			Input.action_release("crouch")
		await _frames(1)
	return me.global_position.z - z


func _tapping() -> void:
	var plain := await _run_with_taps(0, 0)
	for t: Array in [[42, 3], [122, 21], [122, 54]]:
		var far := await _run_with_taps(t[0], t[1])
		print("  6 s, crouch every %d ticks for %d: %.1f m, sprinting %.1f m" % [t[0], t[1], far, plain])
		_ok(far <= plain, "tapping crouch every %.1f s is not faster than sprinting" % (t[0] / 60.0))


## A crouch pressed just before the landing slides on it, one pressed well before does not.
func _buffer() -> void:
	for early in [3, 20]:
		await _place(FLAT)
		me.global_position.y += 2.0
		me.velocity = Vector3(0, 0, Player.SPRINT_SPEED)
		me._dive_used = true # no air dive left, so the press can only be a slide
		# Fall until `early` ticks before the floor: s = v t + g t^2 / 2.
		var t: float = early / 60.0
		for i in 120:
			await _frames(1)
			if FLAT.y + 0.02 >= me.global_position.y + me.velocity.y * t - 11.0 * t * t:
				break
		_ok(not me.is_on_floor(), "still in the air when crouch is tapped, %d ticks early" % early)
		Input.action_press("crouch")
		await _frames(2)
		Input.action_release("crouch")
		var slid := false
		for i in 30:
			await _frames(1)
			slid = slid or me.is_sliding()
		_ok(slid == (early == 3), "crouch %d ticks before the landing %s" % [early, "slides on it" if early == 3 else "is forgotten"])


func _dives() -> void:
	# In the air with sprint: the press is the dive's, and it is not kept for a slide after it.
	await _place(FLAT)
	me.global_position.y += 1.2
	me.velocity = Vector3(0, 0, Player.SPRINT_SPEED)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _frames(3)
	Input.action_press("crouch")
	var dived := false
	var slid := false
	for i in 60:
		await _frames(1)
		if i == 2:
			Input.action_release("crouch")
		dived = dived or me.is_diving()
		slid = slid or me.is_sliding()
	_ok(dived and not slid, "sprint + crouch in the air is still the dive, and only the dive")
	# On the ground: slide, then jump.
	await _place(FLAT)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _frames(45)
	var before := _hspeed()
	Input.action_press("crouch")
	await _frames(6)
	_ok(me.is_sliding(), "sprint + crouch on the ground slides")
	Input.action_press("jump")
	await _frames(2)
	var sp := _hspeed()
	_ok(me.is_diving(), "and a jump out of it is still the dive")
	_ok(sp <= before + Player.DIVE_BOOST + 0.1, "no faster than before (%.1f m/s from %.1f)" % [sp, before])


## A carry you slide out of: not braked, neither at the press nor where the carry fades out.
func _carry() -> void:
	await _place(FLAT)
	me.velocity = Vector3(0, 0, 16.0)
	me._carry_t = Player.CARRY_TIME
	Input.action_press("move_forward")
	Input.action_press("crouch")
	var worst := 0.0
	var prev := 16.0
	var n := 0
	for i in 240:
		await _frames(1)
		if i > 1 and not me.is_sliding():
			break
		n = i
		worst = maxf(worst, prev - _hspeed())
		prev = _hspeed()
		if absf(me._carry_t - Player.CARRY_FADE) < 0.01:
			_ok(prev > 13.0, "a carry keeps its speed under a slide (%.1f of 16 m/s)" % prev)
	print("  carry slide: %.2f s, ends at %.1f m/s, worst tick -%.2f m/s" % [n / 60.0, prev, worst])
	_ok(worst < 0.4, "and never drops with a jolt (worst tick -%.2f m/s)" % worst)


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
	_floor(FLAT, 0.0)
	_floor(DOWN, SLOPE)
	_floor(UP, -SLOPE)
	_floor(STEEP, 25.0)
	await _frames(4)
	await _shapes()
	await _ramp_grip()
	await _tapping()
	await _buffer()
	await _dives()
	await _carry()
	_release_all()
	print("SLIDE CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()
