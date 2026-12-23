extends "res://tools/_check_base.gd"
## #624: the killcam shows a killstreak the way the killer played it. Synthetic clips for the exact
## camera work, then a real LOS bash and a real RCXplodie drive that are recorded and played back.
## Per streak: the thing itself is in the replay, the camera is where the killer's was, and nothing is
## left behind afterwards.
##   ./run.sh --headless res://tools/check_killcam_streaks.tscn   → "KILLCAM STREAKS CHECK OK"

const SCRATCH := "user://streaks_check"
const DT := 1.0 / 30.0
const K := 1 # killer
const V := -3 # victim
const O := -4 # someone else
const T_KILL := 4.0
const HOME := Vector3(0, 0, 0)


func _ready() -> void:
	Game.mode = Game.MODE_FFA
	_los_view()
	_los_chain()
	_los_lost_body()
	_los_recall()
	_los_other()
	_car()
	_labels()
	_director()
	_old_and_saved()
	await _real_los()
	await _real_car()
	print("KILLCAM STREAKS CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


# --- Synthetic clips ---

func _pawn_at(pos: Vector3, alive := true) -> Array:
	return [pos, 0.0, 0.0, 0.0, 0, alive, 0, 0.0, 0.0, 0.0, 0.0, false, Vector3.INF]


## 30 Hz from 0 to 6 s. `streak(t)` gives slot 4 for that moment ({} for none), `body(t)` the killer's body.
func _clip(streak: Callable, body: Callable, info: Dictionary, events: Array = []) -> Dictionary:
	var frames := []
	for i in 181:
		var t := i * DT
		var pawns := {K: _pawn_at(body.call(t)), V: _pawn_at(Vector3(0, 0, -22), t <= T_KILL), O: _pawn_at(Vector3(9, 0, 9))}
		var f := [t, pawns, PackedVector3Array(), []]
		var s: Dictionary = streak.call(t)
		if not s.is_empty():
			f.append(s)
		frames.append(f)
	var all := {"k": K, "v": V, "kt": 0, "vt": 0, "kn": "K", "vn": "V"}
	all.merge(info, true)
	events.append([T_KILL, "death", V])
	return {"t_kill": T_KILL, "frames": frames, "events": events, "info": all,
		"meta": {K: ["K", 0], V: ["V", 0], O: ["O", 0]}}


func _play(clip: Dictionary) -> Killcam:
	var kc := Killcam.new()
	add_child(kc)
	kc._clips[V] = clip
	kc.play_final(clip.info)
	_ok(kc.is_playing(), "the replay plays")
	return kc


func _at(kc: Killcam, t: float) -> void:
	kc._pt = t
	kc._frame_i = 0 # the player only walks forward; the checks also step back
	KillcamPuppets.apply_frames(kc, t)


func _cam() -> Vector3:
	return get_viewport().get_camera_3d().global_position


func _stop(kc: Killcam) -> void:
	var stage: Node = kc._streaks._stage
	kc._end_playback()
	_ok(kc._streaks == null and stage.is_queued_for_deletion(), "nothing of the streak stays behind")
	kc.free()


## The hands leave the body at 1 s, fly down -z at 6 m/s with a slow turn, and are gone after the kill.
func _hands(t: float, until := T_KILL, kills := 0) -> Dictionary:
	if t < 1.0 or t > until:
		return {}
	return {"los": {K: [Vector3(0, 1.6, -(t - 1.0) * 6.0), (t - 1.0) * 0.1, -0.2, kills, 0.0]}}


func _los_view() -> void:
	print("-- LOS: the camera on the hands, the body clicks to them")
	var info := {"w": "melee"}
	# Live: the body stands at home until the kill and is next to the hands right after it.
	var body := func(t: float) -> Vector3: return HOME if t <= T_KILL else Vector3(0, 0, -18.6)
	var kc := _play(_clip(func(t: float) -> Dictionary: return _hands(t), body, info))
	var g: Dictionary = kc._ghosts[K]
	_at(kc, 0.5)
	_ok(_cam().distance_to(Vector3(0, Player.STAND_EYE, 0)) < 0.2, "before the release: the killer's own eyes")
	_ok(not (g.body as Node3D).visible, "and no body in the way of them")
	_at(kc, 2.5)
	var h: Node3D = kc._streaks._hands.get(K)
	_ok(_cam().distance_to(Vector3(0, 1.6, -9.0)) < 0.05, "in flight the camera is on the hands")
	var cam := get_viewport().get_camera_3d()
	_ok(absf(cam.rotation.y - 0.15) < 0.01 and absf(cam.rotation.x + 0.2) < 0.01, "and looks where they looked")
	_ok(is_equal_approx(cam.fov, Game.fov), "with the player's own field of view")
	_ok(h != null and h.is_visible_in_tree() and h.global_position.distance_to(cam.global_position) < 0.05, "the hands are in view")
	_ok(h.get_child_count() == 2, "both of them")
	_ok((g.body as Node3D).visible, "the body they left is there")
	var nut := (g.root as Node3D).get_node_or_null("LosCoconut") as Node3D
	_ok(nut != null and nut.visible, "in its coconut")
	_ok(not is_instance_valid(g.model) or not (g.model as Node3D).visible, "without a gun, like live")
	_at(kc, T_KILL + 0.02)
	var out := h.global_position.distance_to(cam.global_position)
	_ok(out > 0.1, "the hands punch at the kill (%.2f m)" % out)
	_ok(_cam().z < -18.5, "and the camera goes along to the victim (z %.1f)" % _cam().z)
	_ok(kc._streaks.source().is_finite(), "the victim breaks away from the hands, not from the body")
	_at(kc, T_KILL + Killcam.SLOW_TO + 0.1)
	_ok(_cam().distance_to(Vector3(0, Player.STAND_EYE, -18.6)) < 0.3, "then the body has clicked to the hands")
	_ok(not h.visible and not nut.visible and not (g.body as Node3D).visible, "without hands, coconut or body in the picture")
	_at(kc, 2.5)
	_ok(h.visible and _cam().distance_to(Vector3(0, 1.6, -9.0)) < 0.05, "a step back finds the hands again")
	_stop(kc)


func _los_chain() -> void:
	print("-- LOS: three kills in one flight")
	var streak := func(t: float) -> Dictionary: return _hands(t, 9.0, int(t > 2.0) + int(t > 3.0) + int(t > T_KILL))
	var body := func(t: float) -> Vector3: return Vector3(0, 0, -(floorf(t) - 1.0) * 6.0) if t >= 2.0 else HOME
	var kc := _play(_clip(streak, body, {"w": "melee"}))
	for hit in [2.0, 3.0, T_KILL]:
		_at(kc, hit + 0.06)
		var h: Node3D = kc._streaks._hands[K]
		_ok(h.global_position.distance_to(_cam()) > 0.1, "a bash at the kill of %.0f s" % hit)
		_at(kc, hit + 0.5)
		_ok(h.global_position.distance_to(_cam()) < 0.05, "and the hands are back for the next one")
	_ok(kc._streaks.away() == "los", "the camera never left the hands")
	_stop(kc)


func _los_lost_body() -> void:
	print("-- LOS: a client whose copy of the body never came")
	var kc := _play(_clip(func(t: float) -> Dictionary: return _hands(t), func(_t: float) -> Vector3: return HOME, {"w": "melee"}))
	_at(kc, 5.5)
	_ok(kc._streaks.away() == "los" and _cam().z < -18.5, "the camera stays at the hit instead of jumping back")
	_ok((kc._streaks._hands[K] as Node3D).visible, "with the hands in view")
	_stop(kc)


func _los_recall() -> void:
	print("-- LOS: called back before the kill")
	var kc := _play(_clip(func(t: float) -> Dictionary: return _hands(t, 2.0), func(_t: float) -> Vector3: return HOME, {"w": "rifle"}))
	_at(kc, 1.8)
	_ok(kc._streaks.away() == "los", "out while the hands were out")
	_at(kc, 2.2)
	_ok(kc._streaks.away() == "" and _cam().distance_to(Vector3(0, Player.STAND_EYE, 0)) < 0.2, "back in the body right after")
	_ok(is_instance_valid(kc._ghosts[K].model) and (kc._ghosts[K].model as Node3D).visible, "with the gun in hand")
	_ok(not kc._streaks.source().is_finite(), "that kill came from the gun")
	_stop(kc)


func _los_other() -> void:
	print("-- LOS: someone else's, in the killer's view")
	var streak := func(t: float) -> Dictionary: return {"los": {O: [Vector3(3, 2, -5), 0.5, 0.0, 0, 0.0]}} if t < 3.0 else {}
	var kc := _play(_clip(streak, func(_t: float) -> Vector3: return HOME, {"w": "rifle"}))
	_at(kc, 2.0)
	var h: Node3D = kc._streaks._hands.get(O)
	var nut := (kc._ghosts[O].root as Node3D).get_node_or_null("LosCoconut") as Node3D
	_ok(h != null and h.visible and h.global_position.distance_to(Vector3(3, 2, -5)) < 0.05, "their hands float where they were")
	_ok(nut != null and nut.visible, "their body has the coconut")
	_ok(_cam().distance_to(Vector3(0, Player.STAND_EYE, 0)) < 0.2, "the camera stays in the killer's eyes")
	_at(kc, 3.5)
	_ok(not h.visible and not nut.visible, "both gone when it ended")
	_stop(kc)


func _drive(t: float, until := T_KILL) -> Dictionary:
	if t < 1.0 or t > until:
		return {}
	var tilt := Quaternion(Vector3.RIGHT, 0.1)
	return {"rc": {7: [Vector3(2, 0.2, -(t - 1.0) * 7.0), 0.4, K, 1, tilt, 0.03, 0.6, -0.1]}}


func _car() -> void:
	print("-- RCXplodie: the camera behind the car, to the blast")
	var home := func(_t: float) -> Vector3: return HOME
	var boom := [T_KILL, "boom", Vector3(2, 0.2, -21), true]
	var kc := _play(_clip(func(t: float) -> Dictionary: return _drive(t), home, {"w": "rcxd"}, [boom]))
	_at(kc, 2.0)
	var at := Vector3(2, 0.2, -7)
	var c: Dictionary = kc._streaks._cars.get(7, {})
	_ok(not c.is_empty() and (c.root as Node3D).is_visible_in_tree(), "the car is in the replay")
	_ok((c.root as Node3D).global_position.distance_to(at) < 0.05, "where it drove")
	_ok((c.tilt as Node3D).find_children("*", "MeshInstance3D", true, false).size() >= 2, "with its model and roof bar")
	var want := at + Basis(Vector3.UP, 0.6) * RcXdView.OFFSET
	var cam := get_viewport().get_camera_3d()
	_ok(cam.global_position.distance_to(want) < 0.05 and is_equal_approx(cam.fov, RcXdView.FOV), "the camera chases it like the driver's")
	_ok(cam.is_position_in_frustum(at), "and has it in the picture")
	_ok((kc._ghosts[K].body as Node3D).visible, "the driver stands where they stood")
	_ok(kc._streaks._started and not kc._streaks._whoosh.playing, "a car makes no whoosh")
	for late in [T_KILL + 0.3, 5.8]:
		_at(kc, late)
		_ok(kc._streaks.away() == "rc7" and not (c.root as Node3D).visible, "%.1f s: still at the blast, the car is gone" % late)
	_ok(kc._streaks.source().distance_to(Vector3(2, 0.2, -21)) < 0.5, "the victim breaks away from the car")
	_stop(kc)
	var early := [2.0, "boom", Vector3(2, 0.2, -7), true]
	kc = _play(_clip(func(t: float) -> Dictionary: return _drive(t, 2.0), home, {"w": "rifle"}, [early]))
	_at(kc, 2.0 + RcXd.VIEW_HOLD * 0.5)
	_ok(kc._streaks.away() == "rc7", "a blast without the kill is watched for a moment")
	_at(kc, 2.0 + RcXd.VIEW_HOLD + 0.1)
	_ok(kc._streaks.away() == "", "then it is back to the killer's eyes")
	_stop(kc)


func _labels() -> void:
	print("-- the name of the streak")
	var home := func(_t: float) -> Vector3: return HOME
	var none := func(_t: float) -> Dictionary: return {}
	var hands := func(t: float) -> Dictionary: return _hands(t)
	for row in [["LOS", hands, "melee", ""], ["", hands, "melee", "LOS CHAIN"], ["", none, "melee", ""], ["", none, "rifle", ""],
			[StreakDefs.name_of(&"rcxd").to_upper(), none, "rcxd", ""], [StreakDefs.name_of(&"meteor").to_upper(), none, "meteor", ""],
			["", none, "gravity", "GRAVITY KILL"]]:
		var kc := _play(_clip(row[1], home, {"w": row[2], "tags": row[3]}))
		var l := kc._overlay.find_child("StreakName", true, false) as Label
		_ok((l.text if l else "") == row[0], "%s with \"%s\": label \"%s\"" % [row[2], row[3], l.text if l else ""])
		kc._end_playback()
		kc.free()


func _director() -> void:
	print("-- the director")
	var home := func(_t: float) -> Vector3: return HOME
	var clip := _clip(func(t: float) -> Dictionary: return _hands(t), home, {"w": "melee"})
	var f: Array = clip.frames
	_ok(not KillcamDirector.action_at(f, [], 15, K), "standing still is no action")
	_ok(KillcamDirector.action_at(f, [], 60, K), "flying the hands is, while the body stands")
	_ok(absf(KillcamStreaks.speed(f, 60, K) - 6.0) < 0.1, "with the speed of the hands")
	f = _clip(func(t: float) -> Dictionary: return _drive(t), home, {"w": "rcxd"}).frames
	_ok(KillcamDirector.action_at(f, [], 60, K) and absf(KillcamStreaks.speed(f, 60, K) - 7.0) < 0.1, "so is driving, with the car's")
	var still := func(t: float) -> Dictionary: return {"rc": {7: _drive(2.0).rc[7]}} if t > 1.0 else {}
	_ok(not KillcamDirector.action_at(_clip(still, home, {"w": "rcxd"}).frames, [], 60, K), "a parked car is not")


func _old_and_saved() -> void:
	print("-- clips from before, and saved clips")
	var home := func(_t: float) -> Vector3: return HOME
	var kc := _play(_clip(func(_t: float) -> Dictionary: return {}, home, {"w": "melee"}))
	_at(kc, 3.0)
	_ok(kc._streaks.away() == "" and _cam().distance_to(Vector3(0, Player.STAND_EYE, 0)) < 0.2, "a clip without the slot plays as before")
	_stop(kc)
	KillcamClips.folder = SCRATCH
	var rc := func(t: float) -> Dictionary:
		var d := _hands(t)
		d.merge(_drive(t))
		return d
	var path := KillcamClips.save(_clip(rc, home, {"w": "melee"}), &"quay", 0)
	var back := KillcamClips.read(path)
	_ok(str(back.get("error")) == "", "a clip with a streak is saved and read back (%s)" % back.get("error"))
	kc = Killcam.new()
	add_child(kc)
	_ok(kc.play_clip(back.clip), "and plays")
	_at(kc, 2.5)
	_ok(kc._streaks.away() == "los" and _cam().distance_to(Vector3(0, 1.6, -9.0)) < 0.05, "with the camera on the hands")
	_ok(kc._streaks._cars.has(7), "and the car in it")
	_stop(kc)
	KillcamClips.remove(path)
	DirAccess.remove_absolute(SCRATCH)
	KillcamClips.folder = KillcamClips.DIR


# --- The real thing ---

func _pawn(id: int, bot: bool, at: Vector3) -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = id
	p.is_bot = bot
	p.name = ("bot%d" % -id) if bot else str(id)
	p.position = at
	add_child(p)
	return p


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


## A floor, the local player, a bot to hit, and a killcam that records them. The bot stands still.
func _world() -> Array:
	var root := Node3D.new()
	add_child(root)
	var floor := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	col.shape = box
	floor.add_child(col)
	floor.position.y = -0.5
	root.add_child(floor)
	var p := _pawn(K, false, Vector3(0, 0.05, 0))
	var bot := _pawn(V, true, Vector3(0, 0.05, -14))
	var kc := Killcam.new()
	add_child(kc)
	await _frames(20)
	p._spawn_protect = 0.0
	bot._spawn_protect = 0.0
	bot._bot_brain = null
	return [root, p, bot, kc]


func _replay(kc: Killcam, w: String) -> void:
	if not kc._pending_clips.any(func(e: Array) -> bool: return int(e[0]) == V):
		kc.note_death(V)
	Game.clear_radar() # what the end of a round does to every streak
	var left := 200
	while not kc._clips.has(V) and left > 0:
		left -= 1
		await get_tree().physics_frame
	kc.play_final({"k": K, "v": V, "kt": 0, "vt": 0, "kn": "K", "vn": "V", "w": w})
	_ok(kc.is_playing(), "the recorded kill plays back")


func _tidy(w: Array) -> void:
	for n in w:
		(n as Node).queue_free()
	await _frames(4)


func _real_los() -> void:
	print("-- a real LOS bash, recorded and played back")
	var w: Array = await _world()
	var bot: Player = w[2]
	var kc: Killcam = w[3]
	_ok(LosHands.launch(w[1]), "the hands go out")
	var hands := LosHands.for_owner(K)
	hands._yaw = 0.0
	hands._pitch = 0.0
	Input.action_press("move_forward")
	var way := PackedVector3Array()
	for _i in 200:
		await get_tree().physics_frame
		way.append(hands.global_position)
		if hands.global_position.distance_to(bot.global_position + Vector3.UP) < 2.4:
			break
	Input.action_release("move_forward")
	var chest := bot.global_position + Vector3.UP # the bot took a few steps before its brain went
	hands._swing_cd = 0.0
	(w[1] as Player).weapon._melee_cd = 0.0
	hands._request_swing()
	_ok(bot.is_dead, "the bash kills")
	await _replay(kc, "melee")
	var t_kill := float(kc._clip.t_kill)
	_at(kc, t_kill - 0.4)
	_ok(kc._streaks.away() == "los", "before the kill the camera is with the hands")
	var near := INF
	for v in way:
		near = minf(near, v.distance_to(_cam()))
	_ok(near < 0.3, "on the way they really flew (%.2f m off)" % near)
	_at(kc, t_kill + 0.05)
	_ok(kc._streaks.away() == "los" and _cam().distance_to(chest) < 2.4, "at the kill it is at the victim (%.1f m)" % _cam().distance_to(chest))
	kc._end_playback()
	await _tidy(w)
	_ok(get_tree().current_scene.find_children("KillcamStreaks*", "Node3D", true, false).is_empty(), "the scene is clean again")


func _real_car() -> void:
	print("-- a real RCXplodie drive, recorded and played back")
	var w: Array = await _world()
	var bot: Player = w[2]
	var kc: Killcam = w[3]
	_ok(RcXd.launch(w[1]), "the car goes out")
	var car := RcXd.for_owner(K)
	var way := PackedVector3Array()
	Input.action_press("move_forward")
	for _i in 240:
		if not is_instance_valid(car) or car._ended:
			break
		way.append(car.global_position)
		if car.global_position.distance_to(bot.global_position) < 2.0:
			break
		await get_tree().physics_frame
	Input.action_release("move_forward")
	_ok(way[way.size() - 1].distance_to(way[0]) > 4.0, "it drove (%.1f m)" % way[way.size() - 1].distance_to(way[0]))
	if is_instance_valid(car):
		car._detonate()
	await _frames(12)
	_ok(bot.is_dead, "the blast kills")
	await _replay(kc, "rcxd")
	var t_kill := float(kc._clip.t_kill)
	_at(kc, t_kill - 0.5)
	_ok(kc._streaks.away().begins_with("rc") and kc._streaks._cars.size() == 1, "before the kill the camera is with the car")
	var root: Node3D = kc._streaks._cars.values()[0].root
	var near := INF
	for v in way:
		near = minf(near, v.distance_to(root.global_position))
	_ok(root.visible and near < 0.3, "which is on the way it really drove (%.2f m off)" % near)
	_at(kc, t_kill + 1.5)
	_ok(kc._streaks.away().begins_with("rc") and not root.visible, "after it the camera waits at the blast")
	kc._end_playback()
	await _tidy(w)
