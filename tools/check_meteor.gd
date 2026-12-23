extends "res://tools/_check_base.gd"
## Meteor (#619): up, a moment to aim, down on the spot under the look with a blast. Refused without
## room or while carrying, nothing when you die up there, and on every map only onto a real floor inside.
##   godot --headless --path . res://tools/check_meteor.tscn
const PAWN := preload("res://scenes/player.tscn")

## MeteorAim asks root/Main for the map.
class World extends Node3D:
	var map_node: Node3D

var _world := World.new()
var _me: Player
var _foe: Player
var _shy: Player # behind the wall


func _ready() -> void:
	Game.is_offline = true
	Game.round_frozen = false
	Game.mode = Game.MODE_FFA
	_world.name = "Main"
	get_tree().root.add_child.call_deferred(_world)
	await get_tree().physics_frame
	_world.map_node = Node3D.new()
	_world.add_child(_world.map_node)
	_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	_box(Vector3(10, 2, -4), Vector3(0.6, 4, 12)) # a wall east of the landing spot
	_box(Vector3(-30, 4, 0), Vector3(6, 0.4, 6)) # 3.8 m of room under it
	_box(Vector3(-30, 11, 20), Vector3(6, 0.4, 6)) # and 10.8 m
	_me = _pawn(1, Vector3(0, 0.02, 8))
	_foe = _pawn(-1, Vector3(8, 0.02, -4))
	_shy = _pawn(-2, Vector3(11.5, 0.02, -4))
	await _ticks(3)
	_me._spawn_protect = 0.0
	for p in [_me, _foe, _shy]:
		Game.set_hp(p, Player.MAX_HP)
	Game.streak_choices[1] = [&"uav", &"meteor", &"los"]

	_refusals()
	await _flight()
	await _timeout()
	await _called_off()
	await _dead_in_the_air()
	_names()
	_me.queue_free()
	_foe.queue_free()
	_shy.queue_free()
	await _maps()
	print("METEOR CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


func _refusals() -> void:
	var at := _me.global_position
	_me.global_position = Vector3(-30, 0.02, 0)
	_ok(not _fire() and Meteor.for_owner(1) == null, "a roof at 3.8 m: no start, and the charge stays")
	_me.global_position = Vector3(200, 20, 200)
	_ok(not _fire(), "no floor below: no start")
	_me.global_position = at
	Game.flags = [{"carrier": 1}, {"carrier": 0}]
	_ok(not _fire(), "carrying the flag: no start")
	Game.flags = []
	Game.defuse = {"bomb": Defuse.CARRIED, "carrier": 1}
	_ok(not _fire(), "carrying the bomb: no start")
	Game.defuse = {}
	Game.round_frozen = true
	_ok(not _fire(), "a frozen round: no start")
	Game.round_frozen = false
	_ok(not Meteor.launch(_foe), "a bot: no start")
	Meteor.server_strike(1, 0.0, -1.0)
	_ok(Meteor.for_owner(1) == null, "a strike without a Meteor in the air means nothing")


func _flight() -> void:
	_ok(_fire(), "with room it starts and spends the charge")
	_ok(not _fire(), "one at a time: a second charge is kept")
	await _phase(Meteor.Phase.AIM)
	_ok(absf(_me.global_position.y - Meteor.HEIGHT) < 0.1, "18 m up (%.1f)" % _me.global_position.y)
	_look_at(Vector3(6, 0, -4))
	await _ticks(6)
	var m := Meteor.for_owner(1)
	_ok(m.target.distance_to(Vector3(6, 0, -4)) < 0.3, "the marker is on the floor under the look (%s)" % m.target)
	_ok(_me.global_position.y > 17.5 and _me.weapon.trigger_locked(), "it hangs there without a gun")
	_me._spawn_protect = 0.0
	_me.apply_hit(_me.global_position, Vector3.UP, 20.0, false, -1, &"rifle")
	_ok(Game.hp_of(_me) == Player.MAX_HP - 20.0, "and can be shot (%.0f)" % Game.hp_of(_me))
	Input.action_press("fire")
	await _ticks(2)
	Input.action_release("fire")
	_ok(m.phase == Meteor.Phase.FALL, "fire: down")
	for p in [_foe, _shy]:
		p._spawn_protect = 0.0
	await _until_down()
	_ok(_me.global_position.distance_to(Vector3(6, 0, -4)) < 0.4, "it lands on the marker (%s)" % _me.global_position)
	_ok(Game.hp_of(_me) == Player.MAX_HP - 20.0, "the own blast and the fall do nothing to the rider")
	_ok(_foe.is_dead, "an enemy at 2 m dies")
	_ok(not _shy.is_dead and Game.hp_of(_shy) == Player.MAX_HP, "one behind the wall does not")
	await _ticks(20)
	_ok(_me.is_on_floor() and not Meteor.riding(_me) and not _me.weapon.trigger_locked(), "and the body moves on by itself")
	_foe.queue_free() # its respawn would come in the middle of the next one
	_foe = _pawn(-3, Vector3(-30, 0.02, 4))
	Game.set_hp(_foe, Player.MAX_HP)


func _timeout() -> void:
	_me.global_position = Vector3(-30, 0.02, 20)
	await _ticks(2)
	_foe._spawn_protect = 0.0
	_ok(_fire(), "a roof at 10.8 m is high enough")
	await _phase(Meteor.Phase.AIM)
	_ok(_me.global_position.y > 8.0 and _me.global_position.y + 1.8 < 10.8, "lower, under the roof (%.1f)" % _me.global_position.y)
	_look_at(Vector3(-30, 0, 9))
	var t := Time.get_ticks_msec()
	await _phase(Meteor.Phase.FALL)
	t = Time.get_ticks_msec() - t
	_ok(absf(t / 1000.0 - Meteor.AIM_TIME) < 0.25, "without fire it goes down by itself after 1.2 s (%d ms)" % t)
	await _until_down()
	_ok(_me.global_position.distance_to(Vector3(-30, 0, 9)) < 0.5, "on the marker (%s)" % _me.global_position)
	var hp := Game.hp_of(_foe)
	_ok(hp > 40.0 and hp < 95.0, "an enemy at 5 m is hurt, not dead (%.0f)" % hp)


func _called_off() -> void:
	_me.global_position = Vector3(0, 0.02, 8)
	await _ticks(2)
	_fire()
	await _phase(Meteor.Phase.AIM)
	Game.clear_radar()
	_ok(Meteor.for_owner(1) == null and _me.global_position.distance_to(Vector3(0, 0, 8)) < 0.1, "a round end puts it back on the ground")


func _dead_in_the_air() -> void:
	Game.set_hp(_foe, Player.MAX_HP)
	_foe.global_position = Vector3(2, 0.02, 8)
	await _ticks(20)
	_fire()
	await _phase(Meteor.Phase.AIM)
	_look_at(Vector3(2, 0, 7))
	Input.action_press("fire")
	await _ticks(4)
	Input.action_release("fire")
	_me._spawn_protect = 0.0
	_me.apply_hit(_me.global_position, Vector3.UP, 500.0, false, -1, &"rifle")
	_ok(_me.is_dead and Meteor.for_owner(1) == null, "killed on the way down: it is over")
	await _ticks(50)
	_ok(Game.hp_of(_foe) == Player.MAX_HP, "and there is no impact")


func _names() -> void:
	_ok(Game.weapon_display_name(&"meteor") == StreakDefs.name_of(&"meteor"), "the kill has the streak's name")
	_ok(KillFeed.ICONS.has(&"meteor"), "and an icon in the kill feed")
	_ok(Style.detect({"weapon": &"meteor"}) == [Style.METEOR] and Style.POINTS.has(Style.METEOR) and Style.LABELS.has(Style.METEOR), "and is a style kill")
	_ok(StreakDefs.sanitize(["uav", "meteor", "los"]) == [&"uav", &"meteor", &"los"], "it can be picked")
	_ok(StreakDefs.sanitize(["rcxd", "meteor"]) == StreakDefs.default_ids(), "not next to the RCXplodie")


## From over every spawn, looking every way: the landing is a floor inside the map that a body fits on.
func _maps() -> void:
	for id in [&"townhouses", &"foundry", &"rooftops", &"quay", &"skyline"]:
		Game.map_id = id
		_world.map_node.queue_free()
		await get_tree().physics_frame
		_world.map_node = (load(str(Maps.info(id).scene)) as PackedScene).instantiate()
		_world.add_child(_world.map_node)
		await _ticks(6)
		var space := _world.get_world_3d().direct_space_state
		var box := MeteorAim.bounds()
		_ok(box.has_volume() == (id != &"skyline"), "%s: outer walls %s" % [id, "found" if box.has_volume() else "none"])
		var n := 0
		var low := 0
		var home_n := 0
		var bad := ""
		for s in Maps.ffa_spawns(id) + Maps.team_spawns(id, 0) + Maps.team_spawns(id, 1):
			var home := MeteorAim.floor_under(space, s + Vector3.UP)
			if not home.is_finite():
				bad = "no floor under the spawn at %s" % s
				continue
			var up := MeteorAim.rise(space, home, Meteor.HEIGHT)
			if up < Meteor.MIN_RISE:
				low += 1
				continue
			for i in 16:
				for pitch: float in [-1.4, -1.0, -0.7, -0.35, 0.0, 1.0]:
					var at := MeteorAim.landing(space, home + Vector3.UP * up, TAU * i / 16.0, pitch, home)
					n += 1
					home_n += int(at == home)
					if not at.is_finite() or at.y <= Maps.kill_y(id) + 0.01 or (box.has_volume() and not box.grow(0.01).has_point(at)) or not _stands(space, at):
						bad = "%s from %s" % [at, home]
		_ok(bad == "" and n > 500, "%s: %d landings on a floor inside (%d at the start, %d spawns without room) %s" % [id, n, home_n, low, bad])


func _stands(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 0.2)
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if hit.is_empty() or hit.normal.y < 0.7:
		return false
	q = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.1, at + Vector3.UP * 1.75)
	q.collision_mask = 1
	return space.intersect_ray(q).is_empty()


func _fire() -> bool:
	Game.streak_charges[1] = Game.CHARGE_METEOR
	Game.try_activate_streak(1, 1)
	return Game.streak_charges[1] == 0


func _look_at(at: Vector3) -> void:
	var d := at - (_me.global_position + Vector3.UP * MeteorAim.EYE)
	_me._yaw = atan2(-d.x, -d.z)
	_me._pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _phase(which: Meteor.Phase) -> void:
	for _i in 200:
		var m := Meteor.for_owner(1)
		if m == null or m.phase == which:
			return
		await get_tree().physics_frame


func _until_down() -> void:
	for _i in 200:
		if Meteor.for_owner(1) == null:
			return
		await get_tree().physics_frame


func _ticks(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _pawn(id: int, at: Vector3) -> Player:
	var p := PAWN.instantiate() as Player
	p.name = str(id)
	p.peer_id = id
	p.is_bot = id < 0
	p.position = at
	add_child(p)
	if id < 0:
		p._bot_brain = null
	return p


func _box(at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = at
	_world.map_node.add_child(b)
