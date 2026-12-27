extends "res://tools/_check_base.gd"
## #528 point 3: a bullet impact looks and sounds like what it hit. SurfaceKind reads the map's own
## material ids (no map edits), ImpactMarks picks the mark, the debris and the sound per surface, a
## shotgun blast plays one sound, the pools never grow, and every impact sound has a credits line.
##   godot --headless --path . res://tools/check_impact_surface.tscn   → "IMPACT SURFACE CHECK OK"
const MAPS := ["foundry", "quay", "rooftops", "skyline", "townhouses"]
## map: {material id: expected kind}
const EXPECT := {
	"foundry": {"Mat_steel": SurfaceKind.METAL, "Mat_concrete": SurfaceKind.STONE, "Mat_ingot": SurfaceKind.METAL},
	"quay": {"Mat_container": SurfaceKind.METAL, "Mat_concrete": SurfaceKind.STONE, "Mat_brick": SurfaceKind.STONE},
	"rooftops": {"Mat_ac": SurfaceKind.METAL, "Mat_concrete": SurfaceKind.STONE},
	"skyline": {"Mat_plank": SurfaceKind.WOOD, "Mat_steel": SurfaceKind.METAL, "Mat_brick": SurfaceKind.STONE},
	"townhouses": {"Mat_wood": SurfaceKind.WOOD, "Mat_steel": SurfaceKind.METAL, "Mat_brick_w": SurfaceKind.STONE},
}


func _ready() -> void:
	await _check_maps()
	_check_rules()
	await _check_marks()
	_check_credits()
	print("IMPACT SURFACE CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()


func _check_maps() -> void:
	for map in MAPS:
		var root := (load("res://scenes/maps/%s.tscn" % map) as PackedScene).instantiate() as Node3D
		add_child(root)
		for i in 3:
			await get_tree().physics_frame
		var space := root.get_world_3d().direct_space_state
		var counts := [0, 0, 0]
		var by_id := {} # material id -> [CSG children]
		for node in root.find_children("*", "CSGShape3D", true, false):
			var c := node as CSGShape3D
			if c.is_root_shape() or c.operation == CSGShape3D.OPERATION_SUBTRACTION:
				continue
			if not c is CSGBox3D: # ramps and rotated extrusions have no plain top face to aim at
				continue
			var mat := SurfaceKind.material_of(c)
			if mat == null:
				continue
			counts[SurfaceKind.of_material(mat)] += 1
			by_id.get_or_add(mat.resource_scene_unique_id, []).append(c)
		for id in EXPECT[map]:
			var want: int = EXPECT[map][id]
			var parts: Array = by_id.get(id, [])
			# Top-face centre of every child with this material, looked up through its CSG root.
			var right := 0
			for c in parts:
				var box := SurfaceKind.local_box(c)
				var top: Vector3 = c.global_transform * Vector3(box.get_center().x, box.end.y, box.get_center().z)
				if SurfaceKind.of(_csg_root(c), top, c.global_basis.y.normalized()) == want:
					right += 1
			_ok(parts.size() > 0 and right * 5 >= parts.size() * 4, "%s: %s faces read as %s (%d of %d)" % [
				map, id, SurfaceKind.NAMES[want], right, parts.size()])
			# And one real bullet ray straight down on such a top face.
			var shot := -1
			for c in parts:
				var box := SurfaceKind.local_box(c)
				var top: Vector3 = c.global_transform * Vector3(box.get_center().x, box.end.y, box.get_center().z)
				var q := PhysicsRayQueryParameters3D.create(top + Vector3.UP * 0.5, top + Vector3.DOWN * 0.5)
				q.collision_mask = Weapon.HURT_MASK
				var hit := space.intersect_ray(q)
				if hit and (hit.position as Vector3).distance_to(top) < 0.05 and (hit.normal as Vector3).y > 0.9:
					shot = SurfaceKind.of(hit.collider, hit.position, hit.normal)
					break
			if shot >= 0:
				_ok(shot == want, "%s: a ray on %s reads %s" % [map, id, SurfaceKind.NAMES[shot]])
			else:
				print("  SKIP %s: no open top face on %s for a ray" % [map, id])
		_ok(counts[SurfaceKind.STONE] > 0 and counts[SurfaceKind.METAL] > 0,
			"%s has stone and metal shapes (stone %d, metal %d, wood %d)" % [map, counts[0], counts[1], counts[2]])
		root.queue_free()
		await get_tree().process_frame


func _csg_root(c: CSGShape3D) -> CSGShape3D:
	var n: Node = c
	while n.get_parent() is CSGShape3D:
		n = n.get_parent()
	return n as CSGShape3D


func _check_rules() -> void:
	var tagged := StandardMaterial3D.new()
	tagged.set_meta(&"surface", &"wood")
	tagged.metallic = 1.0
	_ok(SurfaceKind.of_material(tagged) == SurfaceKind.WOOD, "metadata `surface` wins over metallic")
	var shiny := StandardMaterial3D.new()
	shiny.metallic = 0.5
	_ok(SurfaceKind.of_material(shiny) == SurfaceKind.METAL, "an untagged metallic material is metal")
	var plain := StandardMaterial3D.new()
	_ok(SurfaceKind.of_material(plain) == SurfaceKind.STONE, "a plain material is stone")
	_ok(SurfaceKind.of(null) == SurfaceKind.STONE, "no collider falls back to stone")


func _box(mat_id: String, metallic: float, pos: Vector3) -> CSGBox3D:
	var mat := StandardMaterial3D.new()
	mat.metallic = metallic
	mat.resource_scene_unique_id = mat_id
	var box := CSGBox3D.new()
	box.material = mat
	box.use_collision = true
	box.position = pos
	add_child(box)
	return box


func _check_marks() -> void:
	var marks := Game.impacts
	var stone := _box("Mat_concrete", 0.0, Vector3(0, 0, -4))
	var metal := _box("Mat_steel", 0.0, Vector3(3, 0, -4))
	var wood := _box("Mat_plank", 0.0, Vector3(-3, 0, -4))
	await get_tree().physics_frame
	marks.add(Vector3(0, 0, -3.5), Vector3.BACK, stone)
	_ok(marks.last_kind == SurfaceKind.STONE, "a concrete hit is stone")
	var children := marks.get_child_count()
	_ok(_shown(marks, 0) == 1 and _shown(marks, 1) == 0, "stone gets the dark mark")
	_ok(not _any_emitting(marks._sparks) and not _any_emitting(marks._splinters), "stone throws no sparks or splinters")
	_ok(_playing(marks) == 1 and _playing_stream(marks) in ImpactMarks.SOUNDS[SurfaceKind.STONE], "stone plays a stone sound")
	marks._last_sound_ms = -1000
	marks.add(Vector3(3, 0, -3.5), Vector3.BACK, metal)
	_ok(marks.last_kind == SurfaceKind.METAL and _shown(marks, 1) == 1, "steel gets the light dent")
	_ok(_any_emitting(marks._sparks), "steel throws sparks")
	_ok(_newest_stream(marks) in ImpactMarks.SOUNDS[SurfaceKind.METAL], "steel plays a metal sound")
	marks._last_sound_ms = -1000
	marks.add(Vector3(-3, 0, -3.5), Vector3.BACK, wood)
	_ok(marks.last_kind == SurfaceKind.WOOD and _any_emitting(marks._splinters), "plank throws splinters")
	_ok(_newest_stream(marks) in ImpactMarks.SOUNDS[SurfaceKind.WOOD], "plank plays a wood sound")
	# A shotgun: eight pellets in one frame make one sound.
	marks.clear()
	marks._last_sound_ms = -1000
	for i in 8:
		marks.add(Vector3(0, 0, -3.5), Vector3.BACK, stone)
	_ok(_playing(marks) == 1, "eight pellets in one frame play one impact sound (got %d)" % _playing(marks))
	# #634: holes stay 15 to 20 seconds, one spot keeps one hole, and what moves or flows keeps none.
	_ok(marks._live == 1, "eight hits on one spot are one hole (%d)" % marks._live)
	marks.add(Vector3(0.3, 0, -3.5), Vector3.BACK, stone)
	_ok(marks._live == 2, "a hit further on is its own hole")
	var water := _box("Mat_water", 0.0, Vector3(0, -5, -4))
	var drone := AnimatableBody3D.new()
	marks.add(Vector3(0, -5, -3.5), Vector3.BACK, water)
	marks.add(Vector3(0, 5, -3.5), Vector3.BACK, drone)
	drone.free()
	_ok(marks._live == 2, "water and a drone keep no hole")
	marks._process(15.0)
	_ok(marks._live == 2 and _shown(marks, 0) == 2, "a hole is still there after 15 s")
	marks._process(5.0)
	_ok(marks._live == 0 and _shown(marks, 0) == 0 and marks._cells.is_empty(), "and gone after 20 s")
	for i in ImpactMarks.POOL * 2: # more holes than the pool holds, each on its own spot
		marks.add(Vector3(i % 32, i / 32, -3.5) * 0.5, Vector3.BACK, stone)
	_ok(marks._live == ImpactMarks.POOL and _shown(marks, 0) == ImpactMarks.POOL and marks._cells.size() == ImpactMarks.POOL,
		"a full pool reuses the oldest holes (%d)" % marks._live)
	for i in 200:
		marks.add(Vector3(3, 0, -3.5), Vector3.BACK, metal)
		marks.add(Vector3(-3, 0, -3.5), Vector3.BACK, wood)
	_ok(marks.get_child_count() == children, "heavy fire adds no nodes (%d)" % marks.get_child_count())
	# The old orange sphere spark is gone from WeaponFx.
	var src := FileAccess.get_file_as_string("res://scripts/weapon_fx.gd")
	_ok(not src.contains("SphereMesh"), "WeaponFx spawns no orange sphere spark any more")
	marks.clear()


func _check_credits() -> void:
	var credits := FileAccess.get_file_as_string("res://CREDITS.md")
	for kind in ImpactMarks.SOUNDS.size():
		for s in ImpactMarks.SOUNDS[kind]:
			var file := (s as AudioStream).resource_path.get_file()
			_ok(credits.contains(file.get_basename().trim_suffix("_0").trim_suffix("_1").trim_suffix("_2")),
				"CREDITS.md lists %s" % file)
	_ok(credits.contains("tools/build_impact_sfx.py"), "CREDITS.md names the build script")


func _any_emitting(ps: Array[CPUParticles3D]) -> bool:
	for p in ps:
		if p.emitting:
			return true
	return false


## Holes out in one layer: 0 the dark mark, 1 the metal dent. From the pool's own books: headless has
## no renderer to ask.
func _shown(marks: ImpactMarks, layer: int) -> int:
	var n := 0
	for i in ImpactMarks.POOL:
		if marks._age[i] >= 0.0 and ImpactMarks._layer(marks._kinds[i]) == layer:
			n += 1
	return n


func _playing(marks: ImpactMarks) -> int:
	var n := 0
	for v in marks._voices:
		if v.playing:
			n += 1
	return n


func _playing_stream(marks: ImpactMarks) -> AudioStream:
	for v in marks._voices:
		if v.playing:
			return v.stream
	return null


func _newest_stream(marks: ImpactMarks) -> AudioStream:
	return marks._voices[(marks._next_voice + ImpactMarks.VOICES - 1) % ImpactMarks.VOICES].stream
