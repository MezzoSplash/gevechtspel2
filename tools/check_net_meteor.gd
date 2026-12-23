extends "res://tools/_check_base.gd"
## One of the two clients of tools/net_meteor.sh (#619), `-- port=N role=user|foe`, in FFA. The user
## rides three Meteors (own click, clicked at once, time-out) while running before and after; the
## foe watches the body. Neither may see it jump, and the server may not correct anything.
const RIDES := 3
var _me: Player
var _role := ""
var _worst := 0.0 # m: the biggest step of the watched body in one tick, against its own line
var _last := Vector3.INF
var _back := 0.0 # m: the biggest step back up after a landing
var _landed_ms := 0
var _watch: Player


func _ready() -> void:
	var port := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			port = int(a.substr(5))
		elif a.begins_with("role="):
			_role = a.substr(5)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("localhost")
	menu.set_host_port(port)
	menu.connect_pressed.emit()
	await _until(func() -> bool: return Game.play_locked() and Game.players().size() == 2, 30.0)
	var live := await _until(_both_alive, 30.0)
	_ok(live, "both players are in a live round")
	if live:
		await get_tree().create_timer(1.0).timeout
		if main.class_select != null and main.class_select.is_open():
			main.class_select.close_silently()
		Game.pause_open = false
		_me = Game.player_for_peer(multiplayer.get_unique_id())
		if _role == "user":
			_watch = _me
			await _user()
		else:
			_watch = Game.players().filter(func(p: Player) -> bool: return p != _me)[0]
			await _foe()
	print("NET METEOR (%s) %s (%d failures)" % [_role, "OK" if fails == 0 else "FAILED", fails])
	finish()


func _physics_process(_delta: float) -> void:
	if _watch == null or not is_instance_valid(_watch) or _watch.is_dead:
		_last = Vector3.INF
		return
	var at := _watch.global_position
	if _last.is_finite():
		if not Meteor.riding(_watch) and _landed_ms > 0:
			_back = maxf(_back, at.y - _last.y)
			_worst = maxf(_worst, at.distance_to(_last))
	_last = at
	if Meteor.riding(_watch):
		_landed_ms = 0
	elif _landed_ms == 0:
		_landed_ms = Time.get_ticks_msec()
		_last = Vector3.INF # the last step of the fall itself


func _user() -> void:
	# A fake: no streak, no Meteor. Nothing may happen, whatever the client says.
	Game.request_streak_choice.rpc_id(1, ["uav", "meteor", "los"])
	await get_tree().create_timer(0.5).timeout
	Game.request_streak.rpc_id(1, 1)
	Game.meteor_strike.rpc_id(1, 0.0, -1.5)
	await get_tree().create_timer(0.8).timeout
	_ok(Meteor.for_owner(_me.peer_id) == null, "without the streak it is refused")
	await get_tree().create_timer(1.5).timeout
	for i in RIDES:
		await _ride(i)
	_ok(_me.corrections == 0, "no position was refused (%d corrections)" % _me.corrections)
	_ok(_back < 0.35, "and the body never went back up after a landing (%.2f m)" % _back)
	_ok(_worst < 1.0, "or jumped (%.2f m in one tick)" % _worst)
	await get_tree().create_timer(2.0).timeout


func _ride(i: int) -> void:
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await get_tree().create_timer(0.5).timeout
	Game.request_streak.rpc_id(1, 1)
	var up := await _until(func() -> bool: return Meteor.riding(_me), 3.0)
	_ok(up, "ride %d: up (at %s, dead %s, room %.1f m)" % [i + 1, _me.global_position, _me.is_dead,
		MeteorAim.rise(_me.get_world_3d().direct_space_state, _me.global_position, 18.0)])
	if not up:
		return
	var m := Meteor.for_owner(_me.peer_id)
	_me._pitch = -1.1 # rad: ~9 m out
	_me._yaw = atan2(_me.global_position.x, _me.global_position.z) # to the middle: not off the quay
	await _until(func() -> bool: return m.phase >= Meteor.Phase.AIM, 2.0)
	if i < 2:
		await get_tree().create_timer(0.5 if i == 0 else 0.02).timeout
		Input.action_press("fire")
		await get_tree().physics_frame
		await get_tree().physics_frame
		Input.action_release("fire")
	_ok(await _until(func() -> bool: return m.phase >= Meteor.Phase.FALL, 2.0), "ride %d: down" % (i + 1))
	print("[meteor] user target %s" % m.target)
	var spot := m.target
	await _until(func() -> bool: return not Meteor.riding(_me), 2.0)
	_ok(_me.global_position.distance_to(spot) < 1.0, "ride %d: on the marker (%.2f m off)" % [i + 1, _me.global_position.distance_to(spot)])
	var from := _me.global_position
	await get_tree().create_timer(1.2).timeout # keeps running
	_ok(Meteor.for_owner(_me.peer_id) == null, "ride %d: the server agrees it is over" % (i + 1))
	_ok(_me.global_position.distance_to(from) > 1.0, "ride %d: and runs on (%.1f m)" % [i + 1, _me.global_position.distance_to(from)])
	Input.action_release("move_forward")
	Input.action_release("sprint")


func _foe() -> void:
	for i in RIDES:
		var them := _watch
		if not await _until(func() -> bool: return not is_instance_valid(them) or Meteor.riding(them), 12.0) or not is_instance_valid(them):
			_ok(false, "ride %d: the foe sees it go up" % (i + 1))
			return
		var m := Meteor.for_owner(them.peer_id)
		_ok(await _until(func() -> bool: return m.phase == Meteor.Phase.FALL, 3.0), "ride %d: the foe hears where it comes down" % (i + 1))
		print("[meteor] foe target %s" % m.target)
		var t := Time.get_ticks_msec()
		var spot := m.target
		await _until(func() -> bool: return Meteor.for_owner(them.peer_id) == null, 3.0)
		t = Time.get_ticks_msec() - t
		_ok(t > 400 and t < 900, "ride %d: %d ms ahead" % [i + 1, t])
		_ok(them.global_position.distance_to(spot) < 1.5, "ride %d: and lands there (%.2f m off)" % [i + 1, them.global_position.distance_to(spot)])
	await get_tree().create_timer(1.2).timeout
	_ok(_back < 0.35, "the body never went back up after a landing (%.2f m)" % _back)
	_ok(_worst < 1.5, "or jumped (%.2f m in one tick)" % _worst)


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
