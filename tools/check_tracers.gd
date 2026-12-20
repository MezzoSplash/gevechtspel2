extends Node
## #528 point 4: every gun has its own tracer (colour, width, life from its WeaponDef), and the same
## look shows for own shots, other players' shots and the killcam replay. A tracer thins out and is
## gone after its life.
##   godot --headless --path . res://tools/check_tracers.tscn   → "TRACERS CHECK OK"
const GUNS := [&"pistol", &"smg", &"rifle", &"lmg", &"revolver", &"sniper", &"shotgun", &"slug"]
var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	_check_data()
	await _check_local()
	_check_net()
	_check_killcam()
	_check_source()
	print("TRACERS CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)


func _check_data() -> void:
	var looks := {}
	var colours := {}
	for id in GUNS:
		var d := Game.weapon_def(id)
		_ok(d != null and d.tracer_width > 0.0 and d.tracer_life > 0.0, "%s has a tracer width and life" % id)
		if d == null:
			continue
		var look := "%s/%.3f/%.3f" % [d.tracer_color.to_html(false), d.tracer_width, d.tracer_life]
		_ok(not looks.has(look), "%s tracer differs from %s" % [id, looks.get(look, "the others")])
		looks[look] = id
		colours[d.tracer_color.to_html(false)] = true
	_ok(colours.size() >= 6, "at least 6 tracer colours over 8 guns (%d)" % colours.size())
	var sniper := Game.weapon_def(&"sniper")
	var smg := Game.weapon_def(&"smg")
	for id in GUNS:
		var d := Game.weapon_def(id)
		if id != &"sniper":
			_ok(sniper.tracer_life > d.tracer_life, "the sniper trail outlasts the %s" % id)
		if id != &"smg":
			_ok(smg.tracer_life <= d.tracer_life, "the 22/s SMG has the shortest tracer (vs %s)" % id)


func _check_local() -> void:
	for i in 5: # the first frames carry the load time in their delta
		await get_tree().process_frame
	var def := Game.weapon_def(&"lmg")
	var t := WeaponFx.make_tracer(self, Vector3.ZERO, Vector3(0, 0, -10), def)
	_ok(t != null and is_equal_approx((t.mesh as BoxMesh).size.x, def.tracer_width), "a tracer has its gun's width")
	var mat := t.material_override as StandardMaterial3D
	_ok(mat.albedo_color == def.tracer_color and mat.emission == def.tracer_glow, "a tracer has its gun's colour and glow")
	# Halfway through its life it is thinner; after its life it is gone.
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(def.tracer_life * 500.0):
		await get_tree().process_frame
	_ok(is_instance_valid(t) and t.scale.x < 1.0 and t.scale.x > WeaponFx.TRACER_END, "a tracer thins out over its life (%s after %d ms)" % [t.scale if is_instance_valid(t) else "gone", Time.get_ticks_msec() - start])
	while Time.get_ticks_msec() - start < int(def.tracer_life * 1000.0) + 120:
		await get_tree().process_frame
	_ok(not is_instance_valid(t), "a tracer is gone after its %.3f s" % def.tracer_life)
	_ok(WeaponFx.make_tracer(self, Vector3.ZERO, Vector3(0, 0, -10), Game.weapon_def(&"shank")) == null,
		"the shank (no tracer width) draws no tracer")


func _check_net() -> void:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = 7
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.weapon.set_process(false)
	p.weapon.def = Game.weapon_def(&"sniper")
	var before := _tracers()
	Combat.spawn_net_tracer(Game, Vector3(0, 30, 0), Vector3(0, 30, -20), p)
	var after := _tracers()
	_ok(after.size() == before.size() + 1, "another player's shot draws one tracer")
	var t: MeshInstance3D = after.back() if after.size() > before.size() else null
	_ok(t != null and (t.material_override as StandardMaterial3D).albedo_color == p.weapon.def.tracer_color,
		"another player's sniper tracer has the sniper colour, not the rifle's")
	p.queue_free()


func _check_killcam() -> void:
	var def := Game.weapon_def(&"shotgun")
	var n := get_tree().current_scene.get_child_count()
	KillcamPuppets.tracer(Game.killcam, Vector3(0, 30, 0), Vector3(0, 30, -20), &"shotgun", 0.5)
	var t := get_tree().current_scene.get_child(get_tree().current_scene.get_child_count() - 1) as MeshInstance3D
	_ok(get_tree().current_scene.get_child_count() == n + 1 and t != null, "the killcam draws a replayed tracer")
	if t:
		_ok((t.material_override as StandardMaterial3D).albedo_color == def.tracer_color, "the killcam tracer has its gun's colour")
		_ok(is_equal_approx((t.mesh as BoxMesh).size.x, def.tracer_width), "the killcam tracer has its gun's width")


func _check_source() -> void:
	for path in ["res://shared/combat.gd", "res://scripts/killcam_puppets.gd"]:
		var src := FileAccess.get_file_as_string(path)
		_ok(not src.contains("BoxMesh.new()"), "%s builds no tracer of its own" % path.get_file())


func _tracers() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in get_tree().root.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is BoxMesh:
			out.append(c)
	return out
