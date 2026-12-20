extends Node
## #527: Townhouses is the reference map for the art guide (docs/art/index.html). This holds the parts
## a script can see: the big surfaces wear their guide swatch and a world_paint pattern (Low turns it
## flat), no world material takes a colour that belongs to the player, and the middle keeps its
## landmark. Layout and gameplay are check_townhouses' job, not this one.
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
	print("check_townhouses_art: %s" % ("OK" if fails == 0 else "%d FAIL" % fails))
	get_tree().quit(1 if fails > 0 else 0)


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
