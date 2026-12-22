extends "res://tools/_check_base.gd"
## The visual detail of every map (#568): MapDetail builds MultiMeshes, and a wrong basis shows up as sheared
## plates, chains the size of a wall or pipes that stick through the building. Per instance this checks:
## - right angles: the axes of the transform are orthogonal, so nothing is sheared;
## - volume: the determinant is not 0, so nothing is squashed flat;
## - size: the mesh times its scale is what that part is meant to be;
## - place: the part stays inside the outer walls;
## - Townhouses only: no window behind a door or a shutter;
## - Foundry only: every part touches the arena, or another part that does, so nothing floats.
## Headless Godot keeps no MultiMesh transforms, so they come from the arrays in the detail script.

const Maps = preload("res://scripts/maps.gd")

## Per map, per array in the detail script: the MultiMesh it fills and what the largest part measures (m),
## longest side first. `true`: may stand on or beyond the outer walls (church towers, strips on the wall). Every Array[Transform3D] in a detail script needs a line here.
const PARTS := {
	&"foundry": {
		"pipes": ["Pipes", Vector3(64.0, 0.32, 0.32)],
		"valves": ["Valves", Vector3(0.5, 0.36, 0.34)],
		"chains": ["Chains", Vector3(0.3, 0.22, 0.22)],
		"hot": ["HotMetal", Vector3(2.6, 2.6, 0.04)],
		"hot_tap": ["HotTap", Vector3(0.95, 0.8, 0.04)],
		"hazard": ["Hazard", Vector3(8.3, 0.14, 0.012)],
		"rail_blue": ["RailBlue", Vector3(5.4, 0.25, 0.06)],
		"rail_orange": ["RailOrange", Vector3(5.4, 0.25, 0.06)],
		"steel": ["Supports", Vector3(15.9, 0.4, 0.2)],
		"toes": ["RampToes", Vector3(3.6, 2.11, 0.95)],
	},
	&"townhouses": {
		"_frames": ["Frames", Vector3(1.29, 0.99, 0.0), true],
		"_glass": ["Glass", Vector3(1.15, 0.85, 0.0), true],
		"_trim_neutral": ["Trim", Vector3(6.0, 0.35, 0.0), true],
		"_lamp_poles": ["LampPosts", Vector3(3.6, 0.1, 0.1)],
		"_lamp_heads": ["LampHeads", Vector3(0.34, 0.34, 0.34)],
		"_posts": ["MooringPosts", Vector3(0.9, 0.16, 0.16)],
		"_hulls": ["BoatHulls", Vector3(5.4, 2.4, 0.9)],
		"_cabins": ["BoatCabins", Vector3(2.2, 1.4, 0.5)],
		"_bike_rows": ["Bikes", Vector3(0.74, 0.14, 0.06)],
		"_bike_wheels": ["BikeWheels", Vector3(0.64, 0.64, 0.04)],
	},
	&"rooftops": {
		"rail_blue": ["RailBlue", Vector3(15.26, 0.1, 0.1)],
		"rail_orange": ["RailOrange", Vector3(15.26, 0.1, 0.1)],
		"panes": ["SkylightGlass", Vector3(2.3, 1.7, 0.0)],
		"pane_frames": ["SkylightFrames", Vector3(2.6, 2.0, 0.0)],
		"chimneys": ["Chimneys", Vector3(2.2, 1.1, 1.1)],
		"pots": ["ChimneyPots", Vector3(0.5, 0.3, 0.3)],
		"tank_shells": ["WaterTanks", Vector3(2.4, 2.2, 2.2)],
		"tank_legs": ["TankLegs", Vector3(2.4, 0.14, 0.14)],
		"fans": ["Fans", Vector3(1.5, 1.5, 0.08)],
		"masts": ["Masts", Vector3(5.0, 0.1, 0.1)],
	},
	&"quay": {
		"bollards": ["Bollards", Vector3(0.75, 0.56, 0.56)],
		"fenders": ["Fenders", Vector3(0.8, 0.5, 0.12)],
		"ropes": ["Ropes", Vector3(1.9, 0.06, 0.06)],
		"pallets": ["Pallets", Vector3(1.2, 1.0, 0.18)],
		"crates": ["Crates", Vector3(0.9, 0.9, 0.9)],
		"rail_blue": ["RailBlue", Vector3(55.2, 0.12, 0.12), true],
		"rail_orange": ["RailOrange", Vector3(55.2, 0.12, 0.12), true],
	},
	&"skyline": {
		"steps": ["FireSteps", Vector3(1.4, 0.9, 0.08)],
		"rails": ["FireRails", Vector3(24.0, 1.0, 0.06)],
		"tanks": ["WaterTanks", Vector3(2.6, 2.2, 2.2)],
		"legs": ["TankLegs", Vector3(1.4, 0.12, 0.12)],
		"masts": ["Masts", Vector3(4.5, 0.09, 0.09)],
		"windows": ["LitWindows", Vector3(1.1, 1.0, 0.06)],
		"neon": ["Neon", Vector3(2.4, 1.1, 0.08)],
	},
}
## Broken before this check existed and not fixed yet. A line that no longer fails must go.
const KNOWN: Array[String] = ["quay/bollards", "quay/ropes", "skyline/tanks"]
const SIZE_SLACK := 0.02 # m
const TOUCH := 0.03 # m; how far apart two parts may be and still count as attached


func _ready() -> void:
	for id in Maps.ORDER:
		await _check_map(id)
	finish()


func _check_map(id: StringName) -> void:
	var scene := (load(Maps.INFO[id]["scene"]) as PackedScene).instantiate()
	add_child(scene)
	await get_tree().process_frame # a CSG shape has no size before its first update
	await get_tree().process_frame
	var detail := scene.find_child("MapDetail", true, false)
	_ok(detail != null, "%s has a MapDetail" % id)
	if detail != null:
		var solids: Array[AABB] = []
		var walls := _walls(detail.get_parent(), solids)
		var parts: Array = [] # [node name, world AABB]
		for prop in detail.get_property_list():
			var value: Variant = detail.get(prop["name"])
			if value is Array and (value as Array).get_typed_builtin() == TYPE_TRANSFORM3D and not (value as Array).is_empty():
				_check_part(id, detail, prop["name"], value, walls, parts)
		_ok(not parts.is_empty(), "%s: %d detail parts" % [id, parts.size()])
		if id == &"foundry":
			_check_attached(id, parts, solids)
			for half in ["B", "O"]:
				_check_surf_mark(scene.find_child("SurfFlank_" + half, true, false), scene.get_node("StripFlankMid_%s/Mark" % half))
	var facades := scene.find_child("KadeblokFacades", true, false)
	if facades != null:
		_check_doors(facades)
	scene.free()


## Inside of the four outer walls when the map has them, else the outside of the whole arena. Fills `solids`.
func _walls(arena: Node, solids: Array[AABB]) -> AABB:
	var all := AABB()
	var by_name := {}
	for n in arena.find_children("*", "CSGShape3D", true, false):
		var s := n as CSGShape3D
		if s is CSGCombiner3D:
			continue
		var b: AABB = s.global_transform * s.get_aabb()
		solids.append(b)
		by_name[String(s.name)] = b
		all = b if solids.size() == 1 else all.merge(b)
	if not by_name.has("WallWest"):
		return all
	var lo := Vector3((by_name["WallWest"] as AABB).end.x, all.position.y, (by_name["WallNorth"] as AABB).end.z)
	var hi := Vector3((by_name["WallEast"] as AABB).position.x, all.end.y, (by_name["WallSouth"] as AABB).position.z)
	if hi.z < lo.z: # north is the +z wall on some maps
		lo.z = (by_name["WallSouth"] as AABB).end.z
		hi.z = (by_name["WallNorth"] as AABB).position.z
	return AABB(lo, hi - lo)


func _check_part(id: StringName, detail: Node, prop: String, xforms: Array, walls: AABB, parts: Array) -> void:
	var line: Array = PARTS.get(id, {}).get(prop, [])
	if line.is_empty():
		_ok(false, "%s/%s has no line in PARTS" % [id, prop])
		return
	var mmi := detail.get_node_or_null(String(line[0])) as MultiMeshInstance3D
	if mmi == null or mmi.multimesh.instance_count != xforms.size():
		_ok(false, "%s/%s fills %s (%d)" % [id, prop, line[0], xforms.size()])
		return
	var mesh_box := mmi.multimesh.mesh.get_aabb()
	var skew := 0
	var flat := 0
	var outside := 0
	var big := Vector3.ZERO
	for local: Transform3D in xforms:
		var xf := mmi.global_transform * local
		var b := xf.basis
		var x := b.x.normalized()
		var y := b.y.normalized()
		var z := b.z.normalized()
		if maxf(absf(x.dot(y)), maxf(absf(y.dot(z)), absf(x.dot(z)))) > 0.001:
			skew += 1
		if absf(b.determinant()) < 1e-6:
			flat += 1
		var world := xf * mesh_box
		if line.size() < 3 and not walls.grow(0.01).encloses(world):
			outside += 1
		var d := [b.x.length() * mesh_box.size.x, b.y.length() * mesh_box.size.y, b.z.length() * mesh_box.size.z]
		d.sort()
		big = big.max(Vector3(d[2], d[1], d[0]))
		parts.append([prop, world])
	var meant: Vector3 = line[1]
	var wrong: PackedStringArray = []
	if skew > 0:
		wrong.append("%d skewed" % skew)
	if flat > 0:
		wrong.append("%d without volume" % flat)
	if outside > 0:
		wrong.append("%d outside the walls" % outside)
	var off := (big - meant).abs()
	if off[off.max_axis_index()] > SIZE_SLACK:
		wrong.append("meant to be %.2v m" % meant)
	var part := "%s/%s" % [id, prop]
	var text := "%s (%d, up to %.2v m)%s" % [part, xforms.size(), big, "" if wrong.is_empty() else ": " + ", ".join(wrong)]
	if part in KNOWN:
		_ok(not wrong.is_empty(), ("known: " if not wrong.is_empty() else "fixed, remove from KNOWN: ") + text)
	else:
		_ok(wrong.is_empty(), text)


## Spreads from the parts that touch the arena to the parts that touch those. What is left floats.
func _check_attached(id: StringName, parts: Array, solids: Array[AABB]) -> void:
	var todo: Array = []
	var loose: Array = []
	for p in parts:
		var b: AABB = (p[1] as AABB).grow(TOUCH)
		(todo if solids.any(func(s: AABB) -> bool: return s.intersects(b)) else loose).append(p)
	while not todo.is_empty() and not loose.is_empty():
		var b: AABB = (todo.pop_back()[1] as AABB).grow(TOUCH)
		var left: Array = []
		for p in loose:
			(todo if (p[1] as AABB).intersects(b) else left).append(p)
		loose = left
	var names := {}
	for p in loose:
		names[p[0]] = int(names.get(p[0], 0)) + 1
	_ok(loose.is_empty(), "%s: every part is attached to something%s" % [id, "" if loose.is_empty() else ", loose: %s" % names])


## The painted line halfway a wall surf lies on the sloped face, over its whole width.
func _check_surf_mark(surf: CSGPolygon3D, mark: MeshInstance3D) -> void:
	var toe := surf.polygon[1]
	var up := (surf.polygon[2] - toe).normalized()
	var on_face := true
	for end in [-0.5, 0.5]:
		var p := surf.global_transform.affine_inverse() * (mark.global_transform * Vector3(end, 0.0, 0.0))
		var from_toe := Vector2(p.x, p.y) - toe
		on_face = on_face and absf(from_toe.cross(up)) < TOUCH and from_toe.dot(up) > 0.0 and from_toe.dot(up) < toe.distance_to(surf.polygon[2])
	_ok(on_face, "foundry: the line on %s lies on its face" % surf.name)


## No window frame of the canal houses shares a spot with a door, shutter or drainpipe (they flicker).
func _check_doors(facades: Node) -> void:
	var unit := AABB(Vector3.ONE * -0.5, Vector3.ONE)
	var frames: Array[AABB] = []
	var others: Array[AABB] = []
	for i in facades._trim.size():
		(frames if facades._trim_colors[i] == facades.FRAME else others).append((facades._trim[i] * unit).grow(-0.002))
	var clashes := others.filter(func(o: AABB) -> bool: return frames.any(func(f: AABB) -> bool: return f.intersects(o)))
	_ok(not frames.is_empty() and clashes.is_empty(), "townhouses: %d doors, shutters and pipes, %d through a window frame" % [others.size(), clashes.size()])
