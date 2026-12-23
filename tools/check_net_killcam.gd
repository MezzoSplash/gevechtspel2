extends "res://tools/_check_base.gd"
## One of the two clients of tools/net_killcam.sh (#624), `-- port=N role=killer|victim streak=los|rcxd|meteor|gravity`.
## The killer makes the round's last kill with that streak. Both watch the final killcam, each from what
## their own machine received, and both must see it the way the killer played it.
const KILLER := Vector3(-14.0, 0.0, 28.0)

var _streak := "los"
var _role := ""
var _me: Player
var _them: Player
var _killer := 0
var _live := PackedVector3Array() # where this machine saw the hands or the car
var _t_live := 0.0 # s it was out
var _spot := Vector3.INF # the victim, just before the kill
var _down := Vector3.INF # the last place this machine had for the Meteor's landing or the bomb


func _ready() -> void:
	var port := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			port = int(a.substr(5))
		elif a.begins_with("role="):
			_role = a.substr(5)
		elif a.begins_with("streak="):
			_streak = a.substr(7)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("localhost")
	menu.set_host_port(port)
	menu.connect_pressed.emit()
	await _until(func() -> bool: return Game.players().size() == 2, 30.0)
	var live := await _until(_both_alive, 30.0)
	_ok(live, "both players are in a live round")
	if live:
		await get_tree().create_timer(1.0).timeout
		if main.class_select != null and main.class_select.is_open():
			main.class_select.close_silently()
		Game.pause_open = false
		_me = Game.player_for_peer(multiplayer.get_unique_id())
		_them = Game.players().filter(func(p: Player) -> bool: return p != _me)[0]
		_killer = (_me if _role == "killer" else _them).peer_id
		Game.request_streak_choice.rpc_id(1, ["uav" if _role == "killer" else "shield", "rcxd" if _streak == "los" else _streak, "los"])
		if await _play_round():
			if _streak in ["meteor", "gravity"]:
				await _watch_from_the_body()
			else:
				await _watch_replay()
	print("NET KILLCAM (%s, %s) %s (%d failures)" % [_streak, _role, "OK" if fails == 0 else "FAILED", fails])
	finish()


func _physics_process(delta: float) -> void:
	var out := _out()
	if out != null:
		_live.append(out.global_position if out is Node3D else Game.player_for_peer(_killer).global_position)
		_t_live += delta
		if _streak in ["meteor", "gravity"]:
			_down = out.get("target" if _streak == "meteor" else "global_position")


## The killer's hands, car, Meteor or bomb on this machine, null when there is none.
func _out() -> Node:
	if _killer == 0:
		return null
	if _streak == "meteor":
		return Meteor.for_owner(_killer)
	if _streak == "gravity":
		return null if GravityBomb.live().is_empty() else GravityBomb.live()[0]
	if _streak == "los":
		return LosHands.for_owner(_killer)
	for c: RcXd in RcXdSpawn.cars(): # for_owner only knows the server's own copy
		if c.owner_peer == _killer and not c._ended:
			return c
	return null


func _play_round() -> bool:
	var k := Game.player_for_peer(_killer)
	var v := _them if _role == "killer" else _me
	if not await _until(func() -> bool: return k.global_position.distance_to(KILLER) < 0.5 and _both_alive(), 20.0):
		_ok(false, "in place")
		return false
	await get_tree().create_timer(2.0).timeout # past the spawn protection
	_spot = v.global_position
	if _role == "killer":
		await _kill(v)
	var dead := await _until(func() -> bool: return not is_instance_valid(v) or v.is_dead, 9.0) and is_instance_valid(v)
	_ok(dead, "the %s kills" % _streak)
	return dead


func _look_at(at: Vector3) -> void:
	var to := at - _me.head.global_position
	_me._yaw = atan2(-to.x, -to.z)
	_me._pitch = atan2(to.y, Vector2(to.x, to.z).length())
	_me.rotation.y = _me._yaw
	_me.head.rotation.x = _me._pitch


func _kill(v: Player) -> void:
	if _streak == "gravity":
		_look_at(v.global_position + Vector3.UP * 0.5) # it leaves the hand the way the thrower looks
		await get_tree().create_timer(0.4).timeout
	Game.request_streak.rpc_id(1, 2 if _streak == "los" else 1)
	if not await _until(func() -> bool: return _out() != null, 3.0):
		_ok(false, "the streak starts")
		return
	if _streak in ["meteor", "gravity"]:
		while _streak == "meteor" and is_instance_valid(_out()) and not v.is_dead:
			_look_at(v.global_position)
			await get_tree().physics_frame
		return
	Input.action_press("move_forward")
	var near := 3.2 if _streak == "los" else 1.8
	var end := Time.get_ticks_msec() + 4000
	while is_instance_valid(_out()) and Time.get_ticks_msec() < end:
		var to: Vector3 = v.global_position - _out().get("global_position")
		if _streak == "los":
			to.y += 1.0
			_out()._yaw = atan2(-to.x, -to.z)
			_out()._pitch = atan2(to.y, Vector2(to.x, to.z).length())
		else:
			_out()._wish = atan2(-to.x, -to.z)
		if to.length() < near:
			break
		await get_tree().physics_frame
	Input.action_release("move_forward")
	if is_instance_valid(_out()):
		print("[killcam] %.1f m from the victim after %.1f s" % [v.global_position.distance_to(_out().get("global_position")), _t_live])
	while not v.is_dead and is_instance_valid(_out()) and Time.get_ticks_msec() < end:
		if _streak == "los":
			_out()._swing_cd = 0.0
			_out()._request_swing()
		else:
			_out()._detonate()
		await get_tree().create_timer(0.6).timeout


## A Meteor and a bomb are watched from the killer's own eyes: up and down again, or at the bomb.
func _watch_from_the_body() -> void:
	var kc: Killcam = Game.killcam
	if not await _until(func() -> bool: return kc.is_playing(), 8.0):
		_ok(false, "the final killcam plays")
		return
	var top := 0.0
	var off := INF
	var shown := 0.0
	var pulled := false
	var last := kc._pt
	var booms: Array = kc._clip.events.filter(func(e: Array) -> bool: return e[1] == "boom")
	var early := kc._t_kill - float(booms.back()[0]) if not booms.is_empty() else INF # s; the rider's own touchdown is ahead of the server
	while kc.is_playing():
		var fx := kc._streaks._fx
		if kc._pt < kc._t_kill - 0.05:
			var cam := get_viewport().get_camera_3d().global_position
			top = maxf(top, cam.y)
			var at := Vector3.INF
			if _streak == "meteor" and fx._meteors.has(_killer):
				var ring: Node3D = fx._meteors[_killer]._mark
				at = ring.global_position if ring != null and ring.is_visible_in_tree() else _down + Vector3.UP * 99.0
			elif _streak == "gravity" and not fx._bombs.is_empty():
				at = (fx._bombs.values()[0].root as Node3D).global_position
				pulled = pulled or fx._bombs.values()[0].pull
			if at.is_finite():
				shown += maxf(kc._pt - last, 0.0)
				off = minf(off, at.distance_to(_down))
		last = kc._pt
		await get_tree().process_frame
	_ok(shown > 0.8, "the %s is in the replay (%.2f s of it; it was out for %.2f s)" % [_streak, shown, _t_live])
	_ok(off < 0.6, "where this machine had it (%.2f m off)" % off)
	if _streak == "meteor":
		_ok(top > 12.0, "and the camera goes up with the killer (%.1f m)" % top)
	else:
		_ok(pulled, "and it pulls before the blast")
	_ok(absf(early) < 0.7, "the blast is in the clip (%.2f s before the kill)" % early)
	await _nothing_left(kc)


func _watch_replay() -> void:
	var kc: Killcam = Game.killcam
	if not await _until(func() -> bool: return kc.is_playing(), 8.0):
		_ok(false, "the final killcam plays")
		return
	var s := kc._streaks
	var with := 0.0
	var off := 0.0
	var seen := true
	var at_kill := INF
	var tail := ""
	var last := kc._pt
	while kc.is_playing():
		var cam := get_viewport().get_camera_3d()
		var t := kc._pt
		if s.away() != "" and cam == s._cam:
			with += maxf(t - last, 0.0)
			var at := cam.global_position
			var thing: Node3D = s._hands.get(_killer) if _streak == "los" else null
			if _streak == "rcxd" and not s._cars.is_empty():
				thing = s._cars.values()[0].root
				at = thing.global_position
			if t < kc._t_kill - 0.1:
				var near := INF
				for p in _live:
					near = minf(near, p.distance_to(at))
				off = maxf(off, near)
				seen = seen and thing != null and thing.is_visible_in_tree()
			elif t < kc._t_kill + 0.15:
				at_kill = minf(at_kill, at.distance_to(_spot + Vector3.UP))
		last = t
		if t > kc._t_kill + Killcam.SLOW_TO + 0.2:
			tail = s.away()
		await get_tree().process_frame
	_ok(with > 0.8, "the camera follows the %s (%.2f s of the clip; it was out for %.2f s)" % [_streak, with, _t_live])
	_ok(seen, "which is in the picture all the way")
	_ok(off < 0.5, "along the way this machine saw it go (%.2f m off at most)" % off)
	_ok(at_kill < 3.6, "to the kill (%.1f m)" % at_kill)
	print("[killcam] after the slow motion the camera is %s" % (("with " + tail) if tail != "" else "in the body"))
	await _nothing_left(kc)


func _nothing_left(kc: Killcam) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(get_tree().root.find_children("KillcamStreaks*", "Node3D", true, false).is_empty() and kc._streaks == null, "nothing stays behind")
	_ok(get_viewport().get_camera_3d() != null, "and the live camera is back")


func _both_alive() -> bool:
	return Game.players().size() == 2 and not Game.play_locked() and Game._round_active \
			and Game.players().all(func(p: Player) -> bool: return not p.is_dead)


func _until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()
