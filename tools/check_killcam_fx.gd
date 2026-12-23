extends "res://tools/check_killcam_streaks.gd"
## #624, the second half: Meteor, Gravity Bomb, Crystal Shield, Overdrive and the UAV in the killcam.
## Same helpers and the same questions as check_killcam_streaks: is the thing itself in the replay, is the
## camera where it should be, and is nothing left behind afterwards.
##   ./run.sh --headless res://tools/check_killcam_fx.tscn   → "KILLCAM FX CHECK OK"

const APEX := Vector3(0, 18, 0)
const LAND := Vector3(0, 0, -20) # 2 m from the victim


func _ready() -> void:
	Game.mode = Game.MODE_FFA
	_meteor()
	_meteor_other()
	_bomb_in_view()
	await _bomb_out_of_view()
	_shield()
	_overdrive()
	_uav()
	_busy_and_saved()
	await _real_meteor()
	await _real_bomb()
	await _real_worn()
	print("KILLCAM FX CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


func _home(_t: float) -> Vector3:
	return HOME


## Up from 1.8 s, aiming from 2.25 s, falling from 3.45 s, down at the kill (4 s).
func _ride(t: float) -> Dictionary:
	if t < 1.8 or t >= T_KILL:
		return {}
	if t < 2.25:
		return {"met": {K: [Meteor.Phase.RISE, Vector3.INF]}}
	return {"met": {K: [Meteor.Phase.AIM if t < 3.45 else Meteor.Phase.FALL, LAND]}}


func _ride_body(t: float) -> Vector3:
	if t < 1.8:
		return HOME
	if t < 2.25:
		return HOME.lerp(APEX, (t - 1.8) / 0.45)
	if t < 3.45:
		return APEX
	var x := minf((t - 3.45) / 0.55, 1.0)
	return APEX.lerp(LAND, x * x)


func _mark_of(fx: MeteorFx) -> Node3D:
	return fx._mark if fx._mark != null and fx._mark.is_visible_in_tree() else null


func _meteor() -> void:
	print("-- Meteor: up, the ring, the fall")
	var boom := [T_KILL, "boom", LAND + Vector3.UP * 0.5, true]
	var kc := _play(_clip(_ride, _ride_body, {"w": "meteor"}, [boom]))
	_at(kc, 2.0)
	_ok(_cam().y > 6.0, "on the way up the camera goes along (%.1f m)" % _cam().y)
	_ok(not (kc._ghosts[K].model as Node3D).visible, "without a gun")
	_at(kc, 3.0)
	var fx: MeteorFx = kc._streaks._fx._meteors.get(K)
	_ok(_cam().distance_to(APEX + Vector3.UP * Player.STAND_EYE) < 0.1, "it hangs at the top")
	_ok(fx != null and _mark_of(fx) != null and _mark_of(fx).global_position.distance_to(LAND) < 0.2, "with the landing ring on the floor, already while aiming")
	_ok(fx != null and fx._rock == null, "and no rock in the rider's own view")
	_at(kc, 3.8)
	_ok(fx.falling and _cam().distance_to(_ride_body(3.8) + Vector3.UP * Player.STAND_EYE) < 0.4, "down along the same line (%.2f m off)" % _cam().distance_to(_ride_body(3.8) + Vector3.UP * Player.STAND_EYE))
	_ok(kc._speed_at(3.9) < 1.0, "the last bit of it in slow motion")
	_at(kc, T_KILL + 0.3)
	_ok(kc._streaks._fx._meteors.is_empty() and fx.is_queued_for_deletion(), "ring and all are gone after the impact")
	_ok(_cam().distance_to(LAND) < 2.0 and (kc._ghosts[K].model as Node3D).visible, "the killer stands there, gun in hand")
	_at(kc, 3.0)
	_ok(kc._streaks._fx._meteors.has(K), "a step back finds it again")
	_stop(kc)


func _meteor_other() -> void:
	print("-- Meteor: someone else's")
	var ride := func(t: float) -> Dictionary:
		var d := _ride(t)
		return {"met": {O: d.met[K]}} if d.has("met") else {}
	var kc := _play(_clip(ride, _home, {"w": "rifle"}))
	_at(kc, 3.0)
	var fx: MeteorFx = kc._streaks._fx._meteors.get(O)
	_ok(fx != null and fx._rock != null and fx._rock.is_visible_in_tree(), "crystal around the rider")
	_ok(_mark_of(fx) == null, "no ring while they aim: nobody saw that")
	_at(kc, 3.7)
	_ok(_mark_of(fx) != null, "the ring shows with the fall, like live")
	_stop(kc)


## Thrown at 1.5 s, on the floor at 2 s at `at`, off at the kill.
func _bomb(t: float, at: Vector3) -> Dictionary:
	if t < 1.5 or t > T_KILL:
		return {}
	if t < 2.0:
		var x := (t - 1.5) / 0.5
		return {"grav": {3: [Vector3(0, 1.5, 0).lerp(at, x) + Vector3.UP * sin(x * PI), K, false, GravityBomb.PULL_TIME]}}
	return {"grav": {3: [at, K, true, T_KILL - t]}}


func _bomb_in_view() -> void:
	print("-- Gravity Bomb: in the killer's view")
	var at := Vector3(0, 0, -12)
	var boom := [T_KILL, "boom", at, true]
	var kc := _play(_clip(func(t: float) -> Dictionary: return _bomb(t, at), _home, {"w": "gravity"}, [boom]))
	_at(kc, 1.75)
	var b: Dictionary = kc._streaks._fx._bombs.get(3, {})
	_ok(not b.is_empty() and (b.root as Node3D).is_visible_in_tree() and (b.root as Node3D).global_position.y > 1.0, "the bomb flies")
	_ok(not b.pull, "without a field yet")
	_at(kc, 3.0)
	var fx: GravityBombFx = b.fx
	_ok(b.pull and fx._edge.is_visible_in_tree() and fx._rings.size() == GravityBombFx.RINGS, "on the floor it pulls, with its rings")
	_ok(absf(fx._t - 1.0) < 0.05, "on the recorded clock (%.2f s)" % fx._t)
	_ok(kc._streaks.away() == "" and get_viewport().get_camera_3d().is_position_in_frustum(at), "seen through the killer's own eyes")
	_at(kc, 1.75)
	_ok(not kc._streaks._fx._bombs[3].pull, "a step back has it in the air again")
	_at(kc, T_KILL + 0.3)
	_ok(kc._streaks._fx._bombs.is_empty(), "after the blast it is gone")
	_ok(kc._streaks.source().distance_to(at) < 0.1, "the victim breaks away from the bomb")
	_stop(kc)


func _bomb_out_of_view() -> void:
	print("-- Gravity Bomb: where the killer does not see it")
	var behind := Vector3(0, 0, 14)
	var kc := _play(_clip(func(t: float) -> Dictionary: return _bomb(t, behind), _home, {"w": "gravity"}))
	_at(kc, 1.8)
	_ok(kc._streaks.away() == "", "the throw is seen by the killer")
	_beside(kc, behind, "looking away")
	_stop(kc)
	var front := Vector3(0, 0, -12)
	var dead := _clip(func(t: float) -> Dictionary: return _bomb(t, front), _home, {"w": "gravity"})
	for f in dead.frames:
		if float(f[0]) > 3.0:
			f[1][K][5] = false
	kc = _play(dead)
	_beside(kc, front, "dead before the blast")
	_stop(kc)
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	(col.shape as BoxShape3D).size = Vector3(30, 8, 0.5)
	wall.add_child(col)
	wall.position = Vector3(0, 4, -8)
	add_child(wall)
	await _frames(3)
	kc = _play(_clip(func(t: float) -> Dictionary: return _bomb(t, front), _home, {"w": "gravity"}))
	_beside(kc, front, "a wall in between")
	_ok(_cam().z < -8.0, "on the bomb's side of the wall (z %.1f)" % _cam().z)
	_stop(kc)
	wall.queue_free()
	await _frames(2)


func _beside(kc: Killcam, at: Vector3, why: String) -> void:
	for t in [2.5, T_KILL + 0.1, 5.5]:
		_at(kc, t)
		var cam := get_viewport().get_camera_3d()
		_ok(kc._streaks.away() == "grav" and cam.is_position_in_frustum(at + Vector3.UP) and _cam().distance_to(at) < 12.0,
			"%s: at %.1f s the camera stands by the bomb (%.1f m)" % [why, t, _cam().distance_to(at)])


func _shards(ring: Node3D) -> int:
	return ring.get_children().filter(func(n: Node) -> bool: return (n as Node3D).visible).size()


## 50 until 2 s, 35 until the kill; the lock comes right after it.
func _worn_slot(t: float) -> Dictionary:
	var out := {"lock": true} if t > T_KILL else {"shield": {K: 50.0 if t < 2.0 else 35.0, V: 20.0}}
	if t > 1.0 and t <= T_KILL:
		out.merge({"od": {K: true, O: true}, "uav": {5: [UavDrone.path_transform(Vector3.ZERO, 20.0, 30.0, 0.0, t), 0, Vector3.ZERO]}})
	return out


func _shield() -> void:
	print("-- Crystal Shield")
	var kc := _play(_clip(_worn_slot, _home, {"w": "rifle"}))
	kc._pt = 1.5
	_at(kc, 1.5)
	var mine: Node3D = kc._streaks._fx._shields[K].ring
	var theirs: Node3D = kc._streaks._fx._shields[V].ring
	_ok(_shards(mine) == 10 and mine.is_visible_in_tree(), "a whole ring round the killer")
	_ok(mine.position.y < -0.2 and theirs.position.y == 0.0, "low in their own view, at chest height on the victim")
	_ok(_shards(theirs) == 4, "worn on the victim (%d shards)" % _shards(theirs))
	CrystalShatter.clear()
	_walk(kc, 1.9, 2.1)
	_ok(_shards(mine) == 7 and CrystalShatter.count() == 3, "three shards fly off when it takes a hit (%d, %d in the air)" % [_shards(mine), CrystalShatter.count()])
	CrystalShatter.clear()
	_walk(kc, 3.9, T_KILL + 0.1)
	_ok(_shards(theirs) == 0 and CrystalShatter.count() >= 4, "the victim's breaks with the body")
	_at(kc, 5.5)
	_ok(_shards(mine) == 7 and mine.is_visible_in_tree(), "the killer's stays on to the end, though the round took it")
	_stop(kc)
	CrystalShatter.clear()


## Forward in the steps of a real replay, so what changes on the way is noticed.
func _walk(kc: Killcam, from: float, to: float) -> void:
	_at(kc, from)
	var t := from
	while t < to:
		t += 1.0 / 60.0
		kc._pt = t
		KillcamPuppets.apply_frames(kc, t)


func _overdrive() -> void:
	print("-- Overdrive")
	var kc := _play(_clip(_worn_slot, _home, {"w": "rifle"}))
	_at(kc, 0.5)
	_ok(kc._streaks._fx._drives.is_empty(), "nothing before it starts")
	_at(kc, 2.0)
	for id in [K, O]:
		var d: Dictionary = kc._streaks._fx._drives.get(id, {})
		_ok(not d.is_empty() and (d.glow as Node3D).is_visible_in_tree() and (d.trail as Node3D).is_visible_in_tree(), "glow and trail on %d" % id)
	_ok(not kc._streaks._fx._drives.has(V), "not on the victim")
	_at(kc, 5.0)
	_ok((kc._streaks._fx._drives[O].glow as Node3D).visible, "still on after the round took it")
	_stop(kc)
	kc = _play(_clip(func(t: float) -> Dictionary: return {"od": {O: true}} if t < 2.0 else {}, _home, {"w": "rifle"}))
	_at(kc, 1.0)
	_at(kc, 3.0)
	_ok(not (kc._streaks._fx._drives[O].glow as Node3D).visible, "off when it runs out by itself")
	_stop(kc)


func _uav() -> void:
	print("-- UAV")
	var kc := _play(_clip(_worn_slot, _home, {"w": "rifle"}))
	for t in [2.0, 3.0, 5.5]:
		_at(kc, t)
		var d: Node3D = kc._streaks._fx._drones.get(5)
		var want := UavDrone.path_transform(Vector3.ZERO, 20.0, 30.0, 0.0, t)
		_ok(d != null and d.is_visible_in_tree() and d.global_position.distance_to(want.origin) < 0.4 and d.global_basis.z.dot(want.basis.z) > 0.99,
			"at %.1f s the drone is on its circle%s" % [t, " (the round took the real one)" if t > T_KILL else ""])
	_ok(get_tree().get_nodes_in_group("uav_drone").is_empty(), "a copy to look at, not one the game counts")
	_stop(kc)


func _busy_and_saved() -> void:
	print("-- the director, and saved clips")
	var f: Array = _clip(_ride, func(_t: float) -> Vector3: return APEX, {"w": "meteor"}).frames
	_ok(not KillcamDirector.action_at(f, [], 30, K) and KillcamDirector.action_at(f, [], 90, K), "hanging in the air to aim counts as action")
	f = _clip(func(t: float) -> Dictionary: return _bomb(t, LAND), _home, {"w": "gravity"}).frames
	_ok(not KillcamDirector.action_at(f, [], 30, K) and KillcamDirector.action_at(f, [], 90, K), "so does a bomb that is out")
	KillcamClips.folder = SCRATCH
	var all := func(t: float) -> Dictionary:
		var d := _worn_slot(t)
		d.merge(_ride(t))
		d.merge(_bomb(t, LAND))
		return d
	var path := KillcamClips.save(_clip(all, _ride_body, {"w": "meteor"}), &"quay", 0)
	var back := KillcamClips.read(path)
	_ok(str(back.get("error")) == "", "a clip with all of it is saved and read back")
	var kc := Killcam.new()
	add_child(kc)
	_ok(kc.play_clip(back.clip), "and plays")
	_at(kc, 3.0)
	var fx := kc._streaks._fx
	_ok(fx._meteors.has(K) and fx._bombs.has(3) and fx._shields.has(K) and fx._drives.has(K) and fx._drones.has(5), "with everything in it")
	_stop(kc)
	KillcamClips.remove(path)
	DirAccess.remove_absolute(SCRATCH)
	KillcamClips.folder = KillcamClips.DIR


# --- The real thing ---

func _look_at(p: Player, at: Vector3) -> void:
	var to := at - p.head.global_position
	p._yaw = atan2(-to.x, -to.z)
	p._pitch = atan2(to.y, Vector2(to.x, to.z).length())
	p.rotation.y = p._yaw
	p.head.rotation.x = p._pitch


func _real_meteor() -> void:
	print("-- a real Meteor, recorded and played back")
	var w: Array = await _world()
	var p: Player = w[1]
	var bot: Player = w[2]
	var kc: Killcam = w[3]
	_ok(Meteor.launch(p), "up")
	var way := PackedVector3Array()
	var spot := Vector3.INF
	for _i in 300:
		if Meteor.for_owner(K) == null:
			break
		if Meteor.for_owner(K).phase == Meteor.Phase.AIM:
			_look_at(p, bot.global_position)
		spot = Meteor.for_owner(K).target
		await get_tree().physics_frame
		way.append(p.global_position)
	_ok(bot.is_dead, "the impact kills (%.1f m from the bot)" % spot.distance_to(bot.global_position))
	await _replay(kc, "meteor")
	var t_kill := float(kc._clip.t_kill)
	var top := 0.0
	var ring := INF
	var off := 0.0
	for i in 40:
		_at(kc, t_kill - 2.0 + i * 0.05)
		top = maxf(top, _cam().y)
		var feet := (kc._ghosts[K].root as Node3D).global_position
		var near := INF
		for j in range(1, way.size()):
			near = minf(near, Geometry3D.get_closest_point_to_segment(feet, way[j - 1], way[j]).distance_to(feet))
		off = maxf(off, near)
		var fx: MeteorFx = kc._streaks._fx._meteors.get(K)
		if fx != null and _mark_of(fx) != null:
			ring = minf(ring, _mark_of(fx).global_position.distance_to(spot))
	_ok(top > 15.0 and off < 0.5, "the replay goes up (%.1f m) and down the way it went (%.2f m off)" % [top, off])
	_ok(ring < 0.3, "with the ring where it came down")
	kc._end_playback()
	await _tidy(w)


func _real_bomb() -> void:
	print("-- a real Gravity Bomb, recorded and played back")
	var w: Array = await _world()
	var bot: Player = w[2]
	var kc: Killcam = w[3]
	var was := Game.killcam
	Game.killcam = kc # a blast reports to the game's own killcam
	_look_at(w[1], bot.global_position + Vector3.UP * 0.5)
	_ok(GravityBomb.launch(w[1]), "thrown")
	var at := Vector3.INF
	for _i in 400:
		var out := GravityBomb.live()
		if out.is_empty():
			break
		at = (out[0] as GravityBomb).global_position
		await get_tree().physics_frame
	_ok(bot.is_dead, "the blast kills")
	await _replay(kc, "gravity")
	var t_kill := float(kc._clip.t_kill)
	_at(kc, t_kill - 0.5)
	var b: Dictionary = kc._streaks._fx._bombs.values()[0] if not kc._streaks._fx._bombs.is_empty() else {}
	_ok(not b.is_empty() and b.pull and (b.root as Node3D).global_position.distance_to(at) < 0.1, "before the kill it pulls where it lay")
	_ok(get_viewport().get_camera_3d().is_position_in_frustum(at + Vector3.UP * 0.5), "in the picture")
	_ok(kc._clip.events.any(func(e: Array) -> bool: return e[1] == "boom" and absf(float(e[0]) - t_kill) < 0.1), "and the blast is in the clip")
	kc._end_playback()
	Game.killcam = was
	await _tidy(w)


func _real_worn() -> void:
	print("-- a real shield, Overdrive and UAV on the kill that ends the round")
	var w: Array = await _world()
	var p: Player = w[1]
	var kc: Killcam = w[3]
	_ok(CrystalShield.launch(p) and Overdrive.launch(p), "worn")
	UavDrone.launch(Game, K, 0, 25.0)
	await _frames(60)
	p.set_armour(p.armour - 15.0)
	await _frames(30)
	kc.note_death(V)
	kc._apply_lock(true) # the round ends: this calls every streak off
	_ok(CrystalShield.for_owner(K) == null and Overdrive.for_owner(K) == null, "the round took them")
	await _replay(kc, "rifle")
	var t_kill := float(kc._clip.t_kill)
	var fx := kc._streaks._fx
	for t in [t_kill - 0.2, t_kill + 1.5]:
		_at(kc, t)
		_ok(fx._shields.has(K) and _shards(fx._shields[K].ring) == 7 and fx._drives.has(K) and (fx._drives[K].glow as Node3D).visible,
			"%+.1f s from the kill: seven shards and the glow" % (t - t_kill))
		_ok(fx._drones.size() == 1 and (fx._drones.values()[0] as Node3D).visible, "and the drone overhead")
	kc._end_playback()
	kc._apply_lock(false)
	await _tidy(w)
	_ok(get_tree().current_scene.find_children("KillcamStreaks*", "Node3D", true, false).is_empty(), "the scene is clean again")
