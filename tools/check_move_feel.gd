extends "res://tools/_check_base.gd"
## #594 headless: what a move sounds like and how the pad shakes. A real pawn jumps, wallruns, wall jumps,
## dives and slides through the real keys on test floors in the sky. Each move plays its own sound once, the
## two loops last exactly as long as the move, follow the speed, and stop on death, in the pause menu and
## at the end of a round. Also: the levels against an enemy's footstep, the camera tilt in a slide, and the
## pad, which only shakes for someone who plays on it with the setting on.
##   godot --headless res://tools/check_move_feel.tscn

const Amb := preload("res://tools/check_ambience.gd")
const FLAT := Vector3(100, 300, -100)
const KEYS := ["sprint", "move_forward", "crouch", "jump"]
const FADE_TICKS := 6 # MoveSound.FADE plus the tick it reacts in, rounded up
const PAD := 3

var me: Player
var snd: MoveSound
var heard: Array[AudioStream] = [] # every one-shot since _place

signal ticked


func _physics_process(_delta: float) -> void:
	if snd != null and snd.shot.stream != null:
		heard.append(snd.shot.stream)
		snd.shot.stream = null
	ticked.emit()


func _box(top: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var s := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	s.shape = sh
	b.add_child(s)
	get_tree().root.add_child(b)
	b.global_position = top - Vector3(0, size.y * 0.5, 0)


func _frames(n: int) -> void:
	for i in n:
		await ticked


func _release_all() -> void:
	for a: String in KEYS:
		Input.action_release(a)


func _place(at: Vector3, v := Vector3.ZERO) -> void:
	_release_all()
	await _frames(2)
	me._reset_style_track()
	me._sliding = false
	me._diving = false
	me._roll_t = 0.0
	me._carry_t = 0.0
	me.crouch = 0.0
	me.rotation.y = PI
	me._yaw = PI
	me.global_position = at + Vector3(0, 0.05, 0)
	me.velocity = Vector3.ZERO
	await _frames(10)
	me.velocity = v
	heard.clear()
	Input.stop_joy_vibration(PAD)


func _names() -> String:
	return ", ".join(heard.map(func(s: AudioStream) -> String: return s.resource_path.get_file()))


func _sprint(ticks: int) -> void:
	Input.action_press("sprint")
	Input.action_press("move_forward")
	await _frames(ticks)


func _one_shots() -> void:
	await _place(FLAT)
	Input.action_press("jump")
	await _frames(60)
	_ok(heard == ([MoveSound.JUMP] as Array[AudioStream]), "a jump plays the jump, once (%s)" % _names())
	await _place(FLAT)
	await _sprint(40)
	Input.action_press("crouch")
	await _frames(6)
	Input.action_press("jump")
	await _frames(5)
	_ok(me.is_diving() and heard == ([MoveSound.DIVE] as Array[AudioStream]), "a slide jump plays the dive, once (%s)" % _names())
	_ok(not snd.slide.playing, "and the slide loop is gone in the dive")
	await _place(FLAT)
	await _sprint(60)
	_ok(heard.is_empty() and not snd.slide.playing and not snd.wallrun.playing, "sprinting plays none of them")


## In the air beside the wall, at speed: the wallrun starts at the touch.
func _to_wall() -> bool:
	await _place(FLAT + Vector3(28.0, 0, -100))
	me.global_position = FLAT + Vector3(29.4, 3.0, -100)
	me.velocity = Vector3(1.5, 1.0, 11.0)
	Input.action_press("sprint")
	Input.action_press("move_forward")
	for i in 30:
		await _frames(1)
		if me.is_wallrunning():
			await _frames(2)
			return true
	return false


func _wall() -> void:
	_ok(await _to_wall(), "on the wall")
	_ok(snd.wallrun.playing and not snd.slide.playing, "a wallrun starts its loop")
	var held := 0
	var ran := 0
	while me.is_wallrunning() and ran < 200:
		ran += 1
		held += int(snd.wallrun.playing)
		await _frames(1)
	_ok(ran > 10 and held == ran, "that lasts as long as the run (%d of %d ticks)" % [held, ran])
	await _frames(FADE_TICKS)
	_ok(not snd.wallrun.playing, "and ends with it")
	_ok(await _to_wall(), "on the wall again")
	heard.clear()
	Input.action_press("jump")
	await _frames(3)
	_ok(heard == ([MoveSound.WALLJUMP] as Array[AudioStream]), "a wall jump plays the wall jump, once (%s)" % _names())
	await _frames(FADE_TICKS)
	_ok(not snd.wallrun.playing, "and the wallrun loop is gone")


func _slide_loop() -> void:
	await _place(FLAT)
	await _sprint(45)
	Input.action_press("crouch")
	await _frames(8)
	var fast := [me._hspeed(), snd.slide.volume_db, snd.slide.pitch_scale]
	_ok(me.is_sliding() and snd.slide.playing, "a slide starts its loop")
	_ok(me.camera.move_roll > Player.SLIDE_TILT * 0.4, "and tilts the camera (%.3f rad)" % me.camera.move_roll)
	var last := fast
	var gap := 0
	for i in 120:
		if not me.is_sliding():
			break
		gap += int(not snd.slide.playing)
		last = [me._hspeed(), snd.slide.volume_db, snd.slide.pitch_scale]
		await _frames(1)
	_ok(gap == 0, "no gap in the loop")
	_ok(last[0] < fast[0] - 2.0 and last[1] < fast[1] - 0.5 and last[2] < fast[2] - 0.03,
			"slower is softer and lower (%.1f m/s %.1f dB x%.2f, then %.1f m/s %.1f dB x%.2f)" % (fast + last))
	await _frames(FADE_TICKS)
	_ok(not snd.slide.playing, "and it ends with the slide")
	await _frames(40)
	_ok(absf(me.camera.move_roll) < 0.002, "the camera is level again")
	var calm := Game.reduce_shake
	Game.reduce_shake = true
	await _place(FLAT)
	await _sprint(45)
	Input.action_press("crouch")
	await _frames(15)
	_ok(me.is_sliding() and absf(me.camera.move_roll) < Player.SLIDE_TILT * maxf(Game.shake_scale(), 0.001) + 0.002,
			"with Reduce screen shake on the tilt shrinks too (%.3f rad)" % me.camera.move_roll)
	Game.reduce_shake = calm


## Each of the three ends both loops, and a jump during it is not played afterwards.
func _silence() -> void:
	var cases := {
		"in the pause menu": [func() -> void: Game.pause_open = true, func() -> void: Game.pause_open = false],
		"at the end of a round": [func() -> void: Game.round_frozen = true, func() -> void: Game.round_frozen = false],
		"when dead": [func() -> void: me.is_dead = true, func() -> void: me.is_dead = false],
	}
	for what: String in cases:
		for wall in [false, true]:
			var loop := snd.wallrun if wall else snd.slide
			if wall:
				await _to_wall()
			else:
				await _place(FLAT)
				await _sprint(45)
				Input.action_press("crouch")
				await _frames(8)
			var before := loop.playing
			heard.clear()
			(cases[what][0] as Callable).call()
			me.jumps += 1
			me.walljumps += 1
			await _frames(FADE_TICKS)
			_ok(before and not loop.playing, "%s the %s loop stops" % [what, "wallrun" if wall else "slide"])
			_release_all()
			await _frames(4)
			(cases[what][1] as Callable).call()
			await _frames(4)
			_ok(heard.is_empty(), "and nothing is played late (%s)" % _names())


func _levels() -> void:
	var amb: Node = Amb.new()
	var step: float = amb._wav(Amb.STEP_PATH).loud_db
	var enemy: float = step + Amb.gain_3d(6.0, Amb.STEP_UNIT, Amb.STEP_DB)
	for e: Array in [["wallrun_loop", MoveSound.WALLRUN_DB, snd.wallrun], ["slide_loop", MoveSound.SLIDE_DB, snd.slide]]:
		var w: Dictionary = amb._wav("res://assets/sounds/%s.wav" % e[0])
		var lvl: float = w.mean_db + e[1][1]
		_ok(lvl <= enemy - 3.0, "your own %s at full speed, %.1f dB, is under an enemy step at 6 m (%.1f dB)" % [e[0], lvl, enemy])
		_ok(w.seam <= 4.0 * w.step + 0.002, "%s wraps without a click (%.4f, usual step %.4f)" % [e[0], w.seam, w.step])
		var s := (e[2] as AudioStreamPlayer3D).stream as AudioStreamWAV
		_ok(absf(s.loop_end / float(s.mix_rate) - w.secs) < 0.02, "and plays whole (%.2f of %.2f s)" % [s.loop_end / float(s.mix_rate), w.secs])
	for e: Array in [["move_jump", MoveSound.JUMP_DB], ["move_walljump", MoveSound.WALLJUMP_DB], ["move_dive", MoveSound.DIVE_DB]]:
		var loud: float = amb._wav("res://assets/sounds/%s.wav" % e[0]).loud_db
		_ok(loud + e[1][0] <= step + Amb.STEP_DB + 6.0, "another player's %s is at most 6 dB over a step of theirs (%+.1f)" % [e[0], loud + e[1][0] - step - Amb.STEP_DB])
	amb.free()
	_ok(me.is_local() and snd.shot.attenuation_model == AudioStreamPlayer3D.ATTENUATION_DISABLED, "your own have no falloff, so their number is their level")
	_ok(RegEx.create_from_string("(?<![\\w.])rand(f|i|f_range|i_range|omize)\\(").search(
			FileAccess.get_file_as_string("res://scripts/move_sound.gd")) == null, "its own random numbers (the replay notices nothing)")


func _shake() -> Vector2:
	return Input.get_joy_vibration_strength(PAD)


func _drop(height: float) -> Vector2:
	await _place(FLAT)
	me.global_position.y += height
	for i in 200:
		await _frames(1)
		if me.is_on_floor():
			break
	await _frames(1)
	return _shake()


func _pad() -> void:
	var was := Game.pad_rumble
	Game.pad_rumble = true
	PadInput.device = PAD
	PadInput.active = true
	var low := await _drop(0.5)
	var high := await _drop(3.0)
	var higher := await _drop(7.0)
	_ok(low == Vector2.ZERO, "a small step down does not shake the pad (%s)" % low)
	_ok(high.y > 0.05 and higher.y > high.y + 0.1, "a landing does, harder from higher (%.2f, %.2f)" % [high.y, higher.y])
	_ok(Input.get_joy_vibration_duration(PAD) <= 0.25, "and briefly (%.2f s)" % Input.get_joy_vibration_duration(PAD))
	await _to_wall()
	Input.stop_joy_vibration(PAD)
	Input.action_press("jump")
	await _frames(2)
	_ok(_shake() != Vector2.ZERO, "a wall jump does")
	await _place(FLAT)
	me._after_grapple_start(false)
	_ok(_shake() != Vector2.ZERO, "the grapple does")
	Game.pad_rumble = false
	_ok(await _drop(7.0) == Vector2.ZERO, "not with Vibration off")
	Game.pad_rumble = true
	PadInput.active = false
	_ok(await _drop(7.0) == Vector2.ZERO, "and not for someone on the keys")
	Game.set_pad_rumble(false)
	Game.pad_rumble = true
	Game.load_settings()
	_ok(not Game.pad_rumble, "the setting is kept")
	Game.set_pad_rumble(was)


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
	snd = me.get_node("MoveSound")
	_box(FLAT, Vector3(60, 1, 240))
	_box(FLAT + Vector3(30.5, 8, 0), Vector3(1, 8, 240))
	await _frames(4)
	_levels()
	await _one_shots()
	await _wall()
	await _slide_loop()
	await _silence()
	await _pad()
	_release_all()
	print("MOVE FEEL CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()
