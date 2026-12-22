extends "res://tools/_check_base.gd"
## #591 headless: the local camera moves every drawn frame, not every physics tick. A real pawn sprints,
## crouches, wall-runs, grapples and pulls itself up on a test floor at 240 frames a second; each frame must make its own
## step, as long as the frame was. A teleport, respawn, correction or snap is a cut and never a sweep,
## turning the mouse shows on the very next frame, and a shot fired mid-strafe goes where the camera looks.
##   godot --headless --path . res://tools/check_smooth_camera.tscn   → "SMOOTH CAMERA CHECK OK"
const FPS := 240
const BASE := Vector3(0, 300, 0)
const START := BASE + Vector3(0, 0.05, 60)
var me: Player


## Runs after everything else in the frame, like the renderer: it sees the camera as it is drawn.
class Probe extends Node:
	var on := false
	var rows: Array[Dictionary] = []
	var hook := Callable()
	var pawn: Player

	func _process(delta: float) -> void:
		if hook.is_valid():
			hook.call()
		if not on:
			return
		var cam := pawn.camera
		var rope := pawn.get_node_or_null("GrappleRope") as GrappleRope
		rows.append({
			"dt": delta, "eye": cam.global_position, "gun": pawn.weapon.global_position, "roll": cam.rotation.z,
			"pitch": cam.rotation.x, "rope": rope._beam.global_position if rope and rope.visible else Vector3.INF,
		})


var probe: Probe


func _box(pos: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	s.shape = sh
	b.add_child(s)
	add_child(b)
	b.global_position = pos


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _release() -> void:
	for a in ["sprint", "move_forward", "move_right", "move_left", "crouch", "jump", "grapple"]:
		Input.action_release(a)


func _place(pos: Vector3, yaw := 0.0) -> void:
	_release()
	me.global_position = pos
	me.velocity = Vector3.ZERO
	me.rotation.y = yaw
	me._yaw = yaw
	me._reset_style_track()
	await _ticks(20)


## Records `n` frames as drawn.
func _record(n: int) -> Array[Dictionary]:
	probe.rows = []
	probe.on = true
	while probe.rows.size() < n:
		await get_tree().process_frame
	probe.on = false
	return probe.rows


## [frames that stood still, the largest error of a step against speed x frame time in m]
func _steps(rows: Array[Dictionary], key: String, speed: float) -> Array:
	var still := 0
	var worst := 0.0
	for i in range(1, rows.size()):
		var d: float = (rows[i][key] - rows[i - 1][key]).length()
		if d < 0.0001:
			still += 1
		worst = maxf(worst, absf(d - speed * rows[i].dt))
	return [still, worst]


## Frames in a row where the value did not change, as a share of all frames.
func _still_share(rows: Array[Dictionary], get_value: Callable) -> float:
	var still := 0
	for i in range(1, rows.size()):
		if absf(float(get_value.call(rows[i])) - float(get_value.call(rows[i - 1]))) < 0.0000001:
			still += 1
	return float(still) / float(rows.size() - 1)


func _ready() -> void:
	Engine.max_fps = FPS
	_box(BASE + Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	_box(BASE + Vector3(60.0, 5, 0), Vector3(1, 10, 200)) # a wall to run along
	me = (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	me.peer_id = 1
	me.position = START
	me.add_to_group("player")
	add_child(me)
	probe = Probe.new()
	probe.pawn = me
	probe.process_priority = 1000
	add_child(probe)
	Game.set("_round_active", true)
	await _ticks(30)
	await _sprint()
	await _stance()
	await _wallrun()
	await _grapple()
	await _mantle()
	await _look()
	await _cuts()
	await _shots()
	_release()
	Engine.max_fps = 0
	print("SMOOTH CAMERA CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


func _sprint() -> void:
	await _place(START)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _ticks(45)
	var speed := me._hspeed()
	var rows := await _record(FPS)
	var ticks_moved := me._hspeed()
	_ok(speed > 10.0 and absf(ticks_moved - speed) < 0.01, "sprints at a constant %.2f m/s" % speed)
	var eye := _steps(rows, "eye", speed)
	_ok(eye[0] == 0, "sprint: every frame makes its own step (%d of %d stood still)" % [eye[0], rows.size()])
	_ok(eye[1] < 0.005, "sprint: each step fits its frame time (worst %.1f mm off)" % (eye[1] * 1000.0))
	# The gun has its own walk bob (`Weapon`: 12 mm sideways, 10 mm up at double rate). A slow frame shows
	# more of it, so its top speed times the frame time is allowed; anything above that is an error.
	var k := speed / Player.WALK_SPEED
	var bob := Vector2(0.012, 0.020).length() * k * (8.0 + 6.0 * k)
	var rel := 0.0
	for i in range(1, rows.size()):
		var d: float = (rows[i].gun - rows[i].eye - rows[i - 1].gun + rows[i - 1].eye).length()
		rel = maxf(rel, d - bob * rows[i].dt)
	_ok(rel < 0.001, "sprint: the gun moves with the camera (worst %.1f mm more than its bob)" % (rel * 1000.0))


func _stance() -> void:
	await _place(START)
	Input.action_press("crouch")
	var all := await _record(60)
	_ok(all[-1].eye.y < all[0].eye.y - 0.4, "crouch: the eye goes down (%.2f m)" % (all[0].eye.y - all[-1].eye.y))
	# Only the way down: before and after it the eye rests.
	var rows := all.filter(func(r): return r.eye.y < all[0].eye.y - 0.0001 and r.eye.y > all[-1].eye.y + 0.0001)
	var share := _still_share(rows, func(r): return r.eye.y)
	_ok(share < 0.05, "crouch: the eye height moves every frame (%d%% stood still)" % roundi(share * 100.0))


func _wallrun() -> void:
	await _place(BASE + Vector3(59.0, 2.0, 60))
	me.global_position = BASE + Vector3(59.05, 2.5, 60)
	me.velocity = Vector3(1.0, 2.0, -12.0)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	Input.action_press("move_right")
	for i in 60:
		await get_tree().physics_frame
		if me._wallrunning:
			break
	_ok(me._wallrunning, "wall run started")
	await _ticks(2)
	var rows := await _record(24)
	var share := _still_share(rows, func(r): return r.roll)
	_ok(share < 0.05, "wall run: the tilt moves every frame (%d%% stood still)" % roundi(share * 100.0))


func _grapple() -> void:
	await _place(START)
	me.start_grapple(BASE + Vector3(0, 12, -20), true)
	Input.action_press("grapple")
	await _ticks(6)
	var rows := await _record(40)
	_ok(me.grappling, "grapple: still pulling")
	var share := _still_share(rows, func(r): return r.rope.length())
	_ok(share < 0.05, "grapple: the rope moves every frame (%d%% stood still)" % roundi(share * 100.0))
	me._grapple.release()


## #593: the pull-up changes the velocity at once, but the body still walks its own path: no frame may show
## more of it than the frame was long. A cut there would show a whole tick (four frames) in one.
func _mantle() -> void:
	_box(BASE + Vector3(-60, 0.85, 40), Vector3(6, 1.7, 20)) # its face is at z = 50
	await _place(BASE + Vector3(-60, 0.05, 54))
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _ticks(4)
	Input.action_press("jump")
	for i in 60:
		await get_tree().physics_frame
		if me._mantle.left > 0.0:
			break
	_ok(me._mantle.left > 0.0, "pull-up started")
	var rows := await _record(60) # 0.25 s: the climb and the first steps on top
	_ok(me._mantle.count == 1 and me.global_position.y > BASE.y + 1.6, "pull-up: on top")
	var still := 0
	var worst := 0.0
	var down := 0.0
	for i in range(1, rows.size()):
		var d: Vector3 = rows[i].eye - rows[i - 1].eye
		still += int(d.length() < 0.0001)
		worst = maxf(worst, d.length() - Player.SPRINT_SPEED * 1.1 * rows[i].dt)
		down = maxf(down, -d.y)
	_ok(still == 0, "pull-up: every frame makes its own step (%d of %d stood still)" % [still, rows.size()])
	_ok(worst < 0.002, "pull-up: no jump in the picture (worst %.1f mm above a sprint)" % (worst * 1000.0))
	_ok(down < 0.005, "pull-up: the eye does not bob back down (%.1f mm)" % (down * 1000.0))


## The mouse is applied whole on the next frame, also between two ticks.
func _look() -> void:
	await _place(START)
	Input.action_press("move_forward")
	await _ticks(20)
	var worst := 0.0
	for i in 40:
		me._yaw += 0.03
		me.rotation.y = me._yaw
		await get_tree().process_frame
		var fwd := -me.camera.global_transform.basis.z
		worst = maxf(worst, absf(wrapf(atan2(-fwd.x, -fwd.z) - me._yaw, -PI, PI)))
	_ok(worst < 0.0001, "look: a turn shows on the next frame, in full (%.5f rad behind)" % worst)


## After `cut` moves the pawn far away while it runs, no frame may show the camera on the way there.
func _cut(what: String, to: Vector3, cut: Callable) -> void:
	await _place(START)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _ticks(20)
	await get_tree().process_frame
	cut.call()
	probe.rows = []
	probe.on = true
	await _ticks(5)
	probe.on = false
	var worst := 0.0
	for r in probe.rows:
		worst = maxf(worst, (r.eye - to - Vector3.UP * Player.STAND_EYE).length())
	_ok(probe.rows.size() > 3 and worst < 2.5, "%s: no sweep (camera at most %.2f m from the new spot)" % [what, worst])


func _cuts() -> void:
	var to := BASE + Vector3(-40, 0.05, -30)
	await _cut("teleport", to, func(): me.global_position = to)
	await _cut("respawn", to, func():
		me._spawn_xform.origin = to
		me.apply_respawn_state())
	await _cut("LOS snap", to, func(): me.apply_snap(to))
	await _cut("hard correction", to, func():
		me._corr_left = 0.0
		me._corr_last_ms = Time.get_ticks_msec()
		me.apply_position_correction(to))
	# A pawn that stops ticking (its tree is held) must not shuttle between its last two ticks.
	await _place(START)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _ticks(20)
	me.set_physics_process(false)
	await _ticks(2)
	var rows := await _record(20)
	me.set_physics_process(true)
	var held := 0.0
	for r in rows:
		held = maxf(held, (r.eye - me.global_position - Vector3.UP * Player.STAND_EYE).length())
	_ok((rows[-1].eye - rows[0].eye).length() < 0.0001 and held < 0.01, "a pawn that does not tick: the camera rests on it")


## Strafing at full speed with a real shot from the gun: aimed just inside a target's edge from the camera
## of that frame every shot hits, just outside none does, and that camera is the one that gets drawn.
func _shots() -> void:
	var foe := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	foe.is_bot = true
	foe.peer_id = 100001
	foe.team_id = 1
	foe.position = START + Vector3(4, 0, -25)
	foe.add_to_group("player")
	add_child(foe)
	foe.set_physics_process(false)
	foe.set_process(false)
	me.team_id = 0
	var gun: WeaponDef = Weapon.LOADOUT.filter(func(x): return x.id == &"rifle")[0].duplicate()
	gun.spread_deg = 0.0
	me.weapon.def = gun
	var shooter := Probe.new() # after the pawn and before the renderer, where the gun's own _process fires
	shooter.pawn = me
	add_child(shooter)
	for inside in [true, false]:
		await _place(START)
		Input.action_press("move_right")
		Input.action_press("sprint")
		await _ticks(20)
		var n := [0, 0, 0.0] # shots, hits, largest camera move after the shot
		var at := [Vector3.ZERO]
		shooter.hook = func():
			var cam := me.camera
			var d := foe.global_position + Vector3.UP * 0.9 - cam.global_position
			var side := d.cross(Vector3.UP).normalized() * (0.3 if inside else 0.5) # the capsule is 0.4 wide
			d = (d + side).normalized()
			me._yaw = atan2(-d.x, -d.z)
			me.rotation.y = me._yaw
			me.head.rotation.x = asin(d.y)
			me._view.frame(me)
			cam.rotation = Vector3.ZERO
			foe.hp = foe.MAX_HP
			foe._spawn_protect = 0.0
			Game.set_hp(foe, foe.MAX_HP)
			me.weapon.ammo = 30
			at[0] = cam.global_position
			me.weapon._fire()
			n[0] += 1
			if foe.hp < foe.MAX_HP:
				n[1] += 1
		probe.hook = func(): n[2] = maxf(n[2], (me.camera.global_position - at[0]).length())
		for i in 60:
			await get_tree().process_frame
		shooter.hook = Callable()
		probe.hook = Callable()
		_ok(n[0] >= 50 and n[1] == (n[0] if inside else 0),
			"strafing at %.1f m/s, aimed %s the edge: %d of %d shots hit" % [me._hspeed(), "inside" if inside else "outside", n[1], n[0]])
		_ok(n[2] < 0.0001, "the shot left from the camera that was drawn (%.2f mm apart)" % (n[2] * 1000.0))
