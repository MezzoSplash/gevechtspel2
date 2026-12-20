extends Node
## #527: Townhouses is the reference map for the art guide (docs/art/index.html). This holds the parts
## a script can see: the big surfaces wear their guide swatch and a world_paint pattern (Low turns it
## flat), no world material takes a colour that belongs to the player, the middle keeps its landmark
## and every other zone has one too (TownhousesLandmarks: decoration only, nowhere a player can be),
## and cover props stay on the guide's height table. Layout and gameplay are check_townhouses' job.
##   godot --headless res://tools/check_townhouses_art.tscn

const PAINT := "res://shaders/world_paint.gdshader"
const TOL := 0.02

## Node -> [guide swatch, world_paint pattern or -1 for any]. Hex values from the guide's
## "Kleur > Townhouses" table.
const SWATCHES := {
	"Ground": [Color("#383D45"), 5], # Asfalt, asphalt grain
	"WallWest": [Color("#575E6B"), 2], # Buitenmuur, slabs
	"WallEast": [Color("#575E6B"), 2],
	"Shed_B": [Color("#7A6652"), -1], # Dekking, hout
	"StallA_O": [Color("#7A6652"), -1],
	"SpawnWall_B": [Color("#45759E"), 2], # Huis, stofblauw: the dull team cousin, on the spawn wall
	"Gable0_B": [Color("#33363B"), -1], # Kozijn / trim
}

## Saturated blue, orange, red and gold belong to the player (guide "Alleen de speler").
const PLAYER := {
	"team blue": Color("#408CF2"), "team orange": Color("#EB6138"),
	"ffa enemy": Color("#DB3D52"), "own name / trick": Color("#FFD14C"),
}
const PLAYER_MIN_DIST := 0.2

## Cover props -> [height above their floor in metres (guide "Dekking": krat 1.10, auto 1.40, truck
## 1.90, container 2.60), floor y]. Both teams' copies.
const PROP_HEIGHTS := {
	"PlanterA": [1.10, 0.0], "BikesA": [1.10, 0.0], "CarA": [1.40, 0.0], "YardCar": [1.40, 0.0],
	"BoatA": [1.40, -3.0], "BoatB": [1.40, -3.0], "StallA": [1.90, 0.0], "GardenWallA": [1.90, 0.0],
	"Shed": [2.60, 0.0],
}
const HEIGHT_TOL := 0.01
const LANDMARK_OVER_WALL := 4.0 # metres a zone landmark shows above the 15 m wall, to read from 40 m

var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["ok  " if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	var map := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(map)
	var arena := map.get_node("Arena")
	for node_name in SWATCHES:
		var n := arena.get_node_or_null(NodePath(node_name)) as CSGShape3D
		_ok(n != null, "%s exists" % node_name)
		if n == null:
			continue
		var want: Color = SWATCHES[node_name][0]
		var pattern: int = SWATCHES[node_name][1]
		var mat: Material = n.get("material")
		var got := _albedo(mat)
		_ok(_close(got, want), "%s wears its swatch #%s (has #%s)" % [node_name, want.to_html(false), got.to_html(false)])
		var sm := mat as ShaderMaterial
		var painted := sm != null and sm.shader != null and sm.shader.resource_path == PAINT
		_ok(painted, "%s is world_paint" % node_name)
		if painted and pattern >= 0:
			_ok(int(sm.get_shader_parameter("pattern")) == pattern, "%s pattern %d" % [node_name, pattern])
	var seen := {}
	for n in arena.find_children("*", "CSGShape3D", true, false):
		var mat: Material = n.get("material")
		if mat == null or seen.has(mat):
			continue
		seen[mat] = true
		var col := _albedo(mat)
		for key in PLAYER:
			var d := _dist(col, PLAYER[key])
			if d < PLAYER_MIN_DIST:
				_ok(false, "%s's colour #%s is %.2f from the %s" % [n.name, col.to_html(false), d, key])
	print("  ok   %d world materials kept off the player colours" % seen.size())
	var cap := arena.get_node_or_null("PortalCap") as Node3D
	_ok(cap != null and cap.position.y >= 10.0, "the drawbridge portal stands 10 m+ (the landmark, guide: 11 m)")
	for prop in PROP_HEIGHTS:
		for side in ["_B", "_O"]:
			var b := arena.get_node_or_null(NodePath(prop + side)) as CSGBox3D
			if b == null:
				_ok(false, "%s%s exists" % [prop, side])
				continue
			var top := b.position.y + b.size.y * 0.5 - float(PROP_HEIGHTS[prop][1])
			_ok(absf(top - float(PROP_HEIGHTS[prop][0])) <= HEIGHT_TOL,
					"%s%s is %.2f m tall (table: %.2f)" % [prop, side, top, PROP_HEIGHTS[prop][0]])
	await get_tree().process_frame
	_landmarks(map)
	print("check_townhouses_art: %s" % ("OK" if fails == 0 else "%d FAIL" % fails))
	get_tree().quit(1 if fails > 0 else 0)


## #527: one landmark per zone, decoration only (no collision, so navmesh, spawns, surfs, cover and
## bullets are untouched), outside the walls or on top of them, tall enough to read from 40 m.
func _landmarks(map: Node3D) -> void:
	var marks := map.get_node_or_null("Landmarks") as TownhousesLandmarks
	_ok(marks != null, "Townhouses has its Landmarks node")
	if marks == null:
		return
	_ok(marks.get_parent() == map, "the landmarks hang off the map root, not the collision combiner (Arena)")
	var outer_x := TownhousesLandmarks.HX + TownhousesLandmarks.WALL_T
	var outer_z := TownhousesLandmarks.HZ + TownhousesLandmarks.WALL_T
	for node_name in TownhousesLandmarks.ZONES:
		var zone: String = TownhousesLandmarks.ZONES[node_name]
		var g := marks.get_node_or_null(NodePath(node_name)) as Node3D
		_ok(g != null, "%s has a landmark (%s)" % [zone, node_name])
		if g == null:
			continue
		var solid := g.find_children("*", "CollisionObject3D", true, false).size() \
				+ g.find_children("*", "CSGShape3D", true, false).size()
		_ok(solid == 0, "%s's landmark has no collision" % zone)
		var box := AABB()
		var first := true
		for m in g.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var bb := mi.global_transform * mi.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
			var col := (mi.material_override as StandardMaterial3D).albedo_color
			for key in PLAYER:
				_ok(_dist(col, PLAYER[key]) >= PLAYER_MIN_DIST, "%s/%s keeps off the %s" % [node_name, mi.name, key])
		var outside := box.position.x >= outer_x or box.end.x <= -outer_x \
				or box.position.z >= outer_z or box.end.z <= -outer_z
		var on_top := box.position.y >= TownhousesLandmarks.WALL_H - 0.001
		_ok(outside or on_top, "%s's landmark is outside the walls or on top of them (x %.1f..%.1f, y %.1f..%.1f, z %.1f..%.1f)" % [
				zone, box.position.x, box.end.x, box.position.y, box.end.y, box.position.z, box.end.z])
		_ok(box.end.y >= TownhousesLandmarks.WALL_H + LANDMARK_OVER_WALL,
				"%s's landmark rises to %.1f m, %.1f+ over the wall" % [zone, box.end.y, LANDMARK_OVER_WALL])


func _albedo(mat: Material) -> Color:
	if mat is StandardMaterial3D:
		return (mat as StandardMaterial3D).albedo_color
	if mat is ShaderMaterial:
		var c: Variant = (mat as ShaderMaterial).get_shader_parameter("albedo")
		if c is Color:
			return c
	return Color.BLACK


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) <= TOL and absf(a.g - b.g) <= TOL and absf(a.b - b.b) <= TOL


func _dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()
