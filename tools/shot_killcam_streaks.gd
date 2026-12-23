extends Node
## #624: renders the final killcam of a round that ends on a killstreak, so a human can judge it. Offline
## on the quay: the player uses the streak on a bot, the round ends, and the real replay is grabbed at a
## few moments around the kill. Only those moments are drawn (`draw=all` for --write-movie), so it takes
## seconds without a GPU. Not part of run_checks.sh (it needs a screen).
##   xvfb-run -a godot --rendering-method gl_compatibility --fixed-fps 30 --path . res://tools/shot_killcam_streaks.tscn -- streak=los out=/tmp
const HOME := Vector3(-14.0, 0.05, 28.0) # a strip of the quay with nothing in the way, along +x
const AWAY := {"los": 16.0, "rcxd": 16.0, "meteor": 15.0, "gravity": 13.0, "worn": 9.0} # worn: shield, Overdrive and UAV
const POINTS: Array[float] = [-1.0, -0.35, 0.03, 0.7, 1.6] # s from the kill
const POINTS_AIR: Array[float] = [-2.45, -1.0, -0.25, 0.03, 1.0] # a Meteor and a bomb take longer

var _streak := "los"
var _out := "/tmp"
var _me: Player
var _bot: Player


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("streak="):
			_streak = a.substr(7)
		elif a.begins_with("out="):
			_out = a.substr(4)
	RenderingServer.render_loop_enabled = false
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	Game.last_bots = 2
	Game.bot_count = 2
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_match_choice(&"quay", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	if not await _until(func() -> bool: return Game._round_active and not Game.play_locked() and Game.players().size() >= 2, 30.0):
		return _stop("no round")
	if main.class_select != null and main.class_select.is_open():
		main.class_select.close_silently()
	Game.pause_open = false
	_me = Game.players().filter(func(p: Player) -> bool: return not p.is_bot)[0]
	_set_up()
	await get_tree().create_timer(2.0).timeout
	await _kill()
	if not _bot.is_dead:
		return _stop("no kill")
	if not await _until(func() -> bool: return Game.killcam.is_playing(), 6.0):
		return _stop("no replay")
	printerr("SHOT KILLCAM STREAKS: replay from frame %d" % Engine.get_process_frames())
	var kc := Game.killcam
	var all := OS.get_cmdline_user_args().has("draw=all")
	RenderingServer.render_loop_enabled = all
	var points := POINTS_AIR if _streak in ["meteor", "gravity"] else POINTS
	var done := 0
	while kc.is_playing():
		if done < points.size() and kc._pt >= kc._t_kill + points[done]:
			RenderingServer.render_loop_enabled = true
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw # the first one still has the textures to load
			var img := get_viewport().get_texture().get_image()
			var path := "%s/%s_%d.png" % [_out, _streak, done + 1]
			img.save_png(path)
			printerr("saved ", path)
			done += 1
			RenderingServer.render_loop_enabled = all
		await get_tree().process_frame
	_stop("replay to frame %d" % Engine.get_process_frames())


func _stop(why: String) -> void:
	printerr("SHOT KILLCAM STREAKS: ", why)
	get_tree().quit()


func _set_up() -> void:
	Game.kill_limit = 1
	var others := Game.players().filter(func(p: Player) -> bool: return p.is_bot)
	_bot = others[0]
	var spots := [HOME + Vector3(AWAY[_streak], 0, 0), HOME + Vector3(5, 0, -7)]
	for i in others.size():
		var b: Player = others[i]
		b._bot_brain = null
		b.velocity = Vector3.ZERO
		b.global_position = spots[i % 2]
		b._yaw = PI / 2.0
		b.rotation.y = PI / 2.0
	_me.global_position = HOME
	_me.velocity = Vector3.ZERO
	_me._yaw = -PI / 2.0
	_me.rotation.y = -PI / 2.0


func _thing() -> Node3D:
	if _streak == "los":
		return LosHands.for_owner(_me.peer_id)
	return RcXd.for_owner(_me.peer_id)


func _kill() -> void:
	_bot._spawn_protect = 0.0
	_bot.hp = 1.0 # one hit has to end it: a bot can carry armour
	if _streak == "worn":
		await _kill_worn()
		return
	var ids: Array = [&"uav", StringName(_streak) if _streak in ["meteor", "gravity"] else &"rcxd", &"los"]
	Game.streak_choices[_me.peer_id] = ids
	Game.streak_charges[_me.peer_id] = StreakDefs.bit(StringName(_streak))
	Game.try_activate_streak(_me.peer_id, StreakSelect.slot_for(Game, _me.peer_id, StringName(_streak)))
	if _streak in ["meteor", "gravity"]:
		await _kill_from_afar()
		return
	var t := 0.0
	Input.action_press("move_forward")
	while is_instance_valid(_thing()) and not _bot.is_dead and t < 8.0:
		var it := _thing()
		var to := _bot.global_position - it.global_position
		var side := sin(t * 3.0) * 0.35 if to.length() > 6.0 else 0.0 # a player does not fly a ruler
		if _streak == "los":
			to.y += 1.0
			it._yaw = atan2(-to.x, -to.z) + side
			it._pitch = atan2(to.y, Vector2(to.x, to.z).length()) + side * 0.4
			if to.length() < 3.0:
				it._swing_cd = 0.0
				it._request_swing()
		else:
			it._wish = atan2(-to.x, -to.z) + side
			if to.length() < 1.8:
				it._detonate()
		t += get_physics_process_delta_time()
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await get_tree().physics_frame


func _look_at(at: Vector3) -> void:
	var to := at - _me.head.global_position
	_me._yaw = atan2(-to.x, -to.z)
	_me._pitch = atan2(to.y, Vector2(to.x, to.z).length())
	_me.head.rotation.x = _me._pitch # what the mouse does


## The Meteor looks around for its spot; the bomb is thrown by the streak key, so the look comes first.
func _kill_from_afar() -> void:
	var t := 0.0
	while not _bot.is_dead and t < 6.0:
		if _streak == "meteor":
			_look_at(_bot.global_position + Vector3(1.5, 0, 4.0 * maxf(1.4 - t, 0.0)))
		t += get_physics_process_delta_time()
		await get_tree().physics_frame


func _kill_worn() -> void:
	var other: Player = Game.players().filter(func(p: Player) -> bool: return p.is_bot and p != _bot)[0]
	other.global_position = _bot.global_position + Vector3(-1.5, 0, 3.0)
	for p: Player in [_me, other]:
		CrystalShield.launch(p)
		Overdrive.launch(p)
	UavDrone.launch(Game, _me.peer_id, _me.team_id, 25.0)
	for d: UavDrone in get_tree().get_nodes_in_group("uav_drone"):
		d.phase0 = -0.5 # over the far side, where the camera looks
	_look_at(_bot.global_position + Vector3(0, 2.6, -1.2))
	await get_tree().create_timer(1.5).timeout
	other.set_armour(other.armour - 15.0)
	await get_tree().create_timer(0.8).timeout
	_look_at(_bot.global_position + Vector3.UP * 1.2)
	await get_tree().create_timer(0.3).timeout
	_bot.apply_hit(_bot.global_position + Vector3.UP, Vector3.RIGHT, 500.0, false, _me.peer_id, &"rifle", 1.0, _me.global_position)


func _until(done: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0:
		if done.call():
			return true
		left -= get_process_delta_time()
		await get_tree().process_frame
	return done.call()
