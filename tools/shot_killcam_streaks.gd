extends Node
## #624: renders the final killcam of a round that ends on a killstreak, so a human can judge it. Offline
## on the quay: the player uses the streak on a bot, the round ends, and the real replay is grabbed at a
## few moments around the kill. Only those moments are drawn (`draw=all` for --write-movie), so it takes
## seconds without a GPU. Not part of run_checks.sh (it needs a screen).
##   xvfb-run -a godot --rendering-method gl_compatibility --fixed-fps 30 --path . res://tools/shot_killcam_streaks.tscn -- streak=los out=/tmp
const HOME := Vector3(-14.0, 0.05, 28.0) # a strip of the quay with nothing in the way, along +x
const AWAY := {"los": 16.0, "rcxd": 16.0}
const POINTS: Array[float] = [-1.0, -0.35, 0.03, 0.7, 1.6] # s from the kill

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
	var done := 0
	while kc.is_playing():
		if done < POINTS.size() and kc._pt >= kc._t_kill + POINTS[done]:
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
	var ids: Array = [&"uav", &"rcxd", &"los"]
	Game.streak_choices[_me.peer_id] = ids
	Game.streak_charges[_me.peer_id] = StreakDefs.bit(StringName(_streak))
	Game.try_activate_streak(_me.peer_id, StreakSelect.slot_for(Game, _me.peer_id, StringName(_streak)))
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


func _until(done: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0:
		if done.call():
			return true
		left -= get_process_delta_time()
		await get_tree().process_frame
	return done.call()
