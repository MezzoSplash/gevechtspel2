extends "res://tools/_check_base.gd"
## One of the two clients of tools/net_gravity.sh (#620), `-- port=N role=user|foe`, in FFA. The user
## throws a bomb 5 m in front of the foe, three times (tools/net_gravity_server.gd puts them there). The
## foe stands still, sprints off, and sprints, jumps and dives off. The foe's own client does the pulling: the server may
## refuse nothing, and neither of the two may see the body snap back.
const ROUNDS := 3
const AIM := Vector3(-8.2, 0.0, 28.0) # it comes down about 1.2 m further
const FOE := Vector3(-2.0, 0.0, 28.0)

var _me: Player
var _them: Player
var _role := ""
var _watch: Player # the foe's body, on both clients
var _last := Vector3.INF
var _worst := 0.0 # m: the biggest step of that body in one tick
var _back := 0.0 # m: the biggest step away from the bomb while the foe stands still
var _still := false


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
		_them = Game.players().filter(func(p: Player) -> bool: return p != _me)[0]
		Game.request_streak_choice.rpc_id(1, ["uav" if _role == "user" else "shield", "gravity", "los"])
		_watch = _them if _role == "user" else _me
		for i in ROUNDS:
			await _round(i)
		_ok(_worst > 0.05 and _worst < 1.0, "the body never jumped (%.2f m in one tick at most)" % _worst)
		_ok(_back < 0.1, "nor went back while it was pulled (%.2f m)" % _back)
	print("NET GRAVITY (%s) %s (%d failures)" % [_role, "OK" if fails == 0 else "FAILED", fails])
	finish()


func _physics_process(_delta: float) -> void:
	var b := _bomb()
	if _watch == null or not is_instance_valid(_watch) or _watch.is_dead or b == null or b.phase != GravityBomb.Phase.PULL:
		_last = Vector3.INF
		return
	var at := _watch.global_position
	if _last.is_finite():
		_worst = maxf(_worst, at.distance_to(_last))
		if _still:
			_back = maxf(_back, at.distance_to(b.global_position) - _last.distance_to(b.global_position))
	_last = at


func _round(i: int) -> void:
	_still = i == 0
	_ok(await _until(func() -> bool: return _both_alive() and _watch.global_position.distance_to(FOE) < 0.5, 20.0), "round %d: in place" % (i + 1))
	if _role == "user":
		await _throw(i)
	if not await _until(func() -> bool: return _bomb() != null and _bomb().phase == GravityBomb.Phase.PULL, 8.0):
		_ok(false, "round %d: a bomb comes down" % (i + 1))
		return
	var spot := _bomb().global_position
	print("[gravity] spot %s" % spot)
	_ok(spot.distance_to(AIM) < 2.0, "round %d: it lands where it was aimed (%.2f m off)" % [i + 1, spot.distance_to(AIM)])
	var refused := _me.corrections # being put in place can cost one: a claim from the old spot is on its way then
	var t := Time.get_ticks_msec()
	if _role == "foe" and i > 0:
		await get_tree().create_timer(0.25).timeout # to notice it
		Input.action_press("move_forward") # the respawn faces away from it
		Input.action_press("sprint")
		if i == 2:
			await get_tree().create_timer(0.15).timeout # a jump from standing still has no speed in this game
			Input.action_press("jump")
			await get_tree().create_timer(0.1).timeout
			Input.action_press("crouch") # a dive
	var near := INF
	var out := 0.0
	while _bomb() != null:
		if not _watch.is_dead:
			out = _watch.global_position.distance_to(spot)
			near = minf(near, out)
		await get_tree().physics_frame
	t = Time.get_ticks_msec() - t
	_ok(t > 1700 and t < 2300, "round %d: %d ms of pulling" % [i + 1, t])
	if i == 0:
		_ok(near < 1.0, "round 1: standing still ends in the middle (%.2f m)" % near)
	else:
		_ok(out > GravityBomb.RADIUS, "round %d: off in time (%.1f m, nearest %.1f)" % [i + 1, out, near])
	await get_tree().create_timer(0.5).timeout
	_ok(_me.corrections == refused, "round %d: no position was refused (%d corrections)" % [i + 1, _me.corrections - refused])
	_ok(_watch.is_dead == (i == 0), "round %d: %s" % [i + 1, "and dies" if i == 0 else "and lives"])
	for a in ["move_forward", "sprint", "jump", "crouch"]:
		Input.action_release(a)


func _throw(i: int) -> void:
	await get_tree().create_timer(1.5).timeout # past the spawn protection of the foe
	var eye := _me.head.global_position
	var flat := Vector3(AIM.x - eye.x, 0.0, AIM.z - eye.z)
	var pitch := BotGrenade.pitches(null, eye, AIM, flat.length())[0]
	_me._yaw = atan2(-flat.x, -flat.z)
	_me._pitch = pitch
	_me.rotation.y = _me._yaw
	_me.head.rotation.x = pitch
	await get_tree().create_timer(0.5).timeout
	Game.request_streak.rpc_id(1, 1)
	_ok(await _until(func() -> bool: return _bomb() != null, 2.0), "round %d: the key throws it" % (i + 1))


func _bomb() -> GravityBomb:
	return GravityBomb._live.values()[0] if not GravityBomb._live.is_empty() else null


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
