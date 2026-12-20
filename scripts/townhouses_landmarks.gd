class_name TownhousesLandmarks
extends Node3D
## #527: one landmark per zone on Townhouses, readable from 40 m (art guide, "Herkenningspunt"). The
## drawbridge portal already marks the middle; this adds the four zones that had nothing:
## - each back alley a tall chimney stack, just outside its outer wall, standing 8-11 m above it:
##   warm brick and square in the west alley, cool brick, slimmer and taller in the east alley;
## - each spawn yard a gable on top of its back wall with a different crane: a wooden hoisting beam
##   with a hook over Blue's yard (south), a steel jib with a hanging crate over Orange's (north).
##
## Pure decoration: plain meshes, no collision, so the navmesh (baked from static colliders), the
## spawns, the surf routes, cover and bullets stay exactly as they were. Nothing sits where a player
## can be: a chimney stands outside the walls, a crane starts on top of the 15 m wall. A mesh that a
## player cannot stand behind changes no sightline either. `check_townhouses_art` holds all of this.

const WALL_H := 15.0 # the outer walls (tools/gen_townhouses.py)
const HX := 32.0
const HZ := 48.0
const WALL_T := 0.8
## Swatches from the guide's "Kleur > Townhouses" table.
const BRICK_WARM := Color("#8C5C38")
const BRICK_COOL := Color("#386B7A")
const WOOD := Color("#7A6652")
const TRIM := Color("#33363B")

## Landmark node -> its zone, for the check.
const ZONES := {
	"ChimneyWest": "west alley",
	"ChimneyEast": "east alley",
	"CraneBlue": "Blue's yard (south)",
	"CraneOrange": "Orange's yard (north)",
}

var _mats := {}


func _ready() -> void:
	_chimney_west()
	_chimney_east()
	_crane_blue()
	_crane_orange()


func _chimney_west() -> void:
	var g := _group("ChimneyWest")
	var x0 := -HX - WALL_T - 2.2 # 0.2 m clear of the wall's outer face
	var x1 := -HX - WALL_T - 0.2
	_box(g, "Stack", Vector3(x0, 0.0, 3.0), Vector3(x1, 23.0, 5.0), BRICK_WARM)
	_box(g, "Band", Vector3(x0 - 0.1, 19.6, 2.9), Vector3(x1 + 0.1, 20.0, 5.1), TRIM)
	_box(g, "Cap", Vector3(x0 - 0.2, 23.0, 2.8), Vector3(x1 + 0.15, 23.5, 5.2), TRIM)


func _chimney_east() -> void:
	var g := _group("ChimneyEast")
	var x0 := HX + WALL_T + 0.2
	var x1 := HX + WALL_T + 1.8
	_box(g, "Stack", Vector3(x0, 0.0, -5.0), Vector3(x1, 26.0, -3.4), BRICK_COOL)
	for y in [18.0, 22.4]:
		_box(g, "Band%d" % int(y), Vector3(x0 - 0.1, y, -5.1), Vector3(x1 + 0.1, y + 0.35, -3.3), TRIM)
	_box(g, "Cap", Vector3(x0 - 0.15, 26.0, -5.15), Vector3(x1 + 0.15, 26.4, -3.25), TRIM)
	_box(g, "Flue", Vector3(x0 + 0.45, 26.4, -4.55), Vector3(x1 - 0.45, 27.4, -3.85), TRIM)


## Blue's yard: a stepped gable on the south wall, a wooden hoisting beam out of its top, a hook on a rope.
func _crane_blue() -> void:
	var g := _group("CraneBlue")
	var z0 := HZ
	var z1 := HZ + WALL_T
	var y := WALL_H
	for step in [[3.0, 1.2], [2.2, 1.2], [1.4, 1.2], [0.7, 1.0]]:
		_box(g, "Step%d" % int(y), Vector3(-step[0], y, z0), Vector3(step[0], y + step[1], z1), BRICK_WARM)
		y += step[1]
	_box(g, "Beam", Vector3(-0.15, 18.0, HZ - 1.8), Vector3(0.15, 18.3, z0), WOOD)
	_beam(g, "Brace", Vector3(0, 16.9, z0), Vector3(0, 18.0, HZ - 1.1), 0.18, WOOD)
	_box(g, "Rope", Vector3(-0.025, 16.5, HZ - 1.62), Vector3(0.025, 18.0, HZ - 1.57), TRIM)
	_box(g, "Hook", Vector3(-0.16, 16.15, HZ - 1.75), Vector3(0.16, 16.5, HZ - 1.45), TRIM)


## Orange's yard: a neck gable on the north wall, a steel jib with a tie rod, a crate on a rope.
func _crane_orange() -> void:
	var g := _group("CraneOrange")
	var z0 := -HZ - WALL_T
	var z1 := -HZ
	_box(g, "Base", Vector3(-3.0, WALL_H, z0), Vector3(3.0, WALL_H + 1.5, z1), BRICK_COOL)
	_box(g, "Neck", Vector3(-1.6, WALL_H + 1.5, z0), Vector3(1.6, WALL_H + 4.5, z1), BRICK_COOL)
	_box(g, "Top", Vector3(-1.0, WALL_H + 4.5, z0), Vector3(1.0, WALL_H + 5.2, z1), TRIM)
	_box(g, "Post", Vector3(-0.12, WALL_H + 4.5, z1 - 0.3), Vector3(0.12, WALL_H + 6.4, z1 - 0.06), TRIM)
	_box(g, "Jib", Vector3(-0.14, 18.6, z1), Vector3(0.14, 18.9, z1 + 3.4), TRIM)
	_beam(g, "Tie", Vector3(0, WALL_H + 6.3, z1 - 0.18), Vector3(0, 18.9, z1 + 3.3), 0.06, TRIM)
	_box(g, "Rope", Vector3(-0.025, 17.4, z1 + 3.0), Vector3(0.025, 18.6, z1 + 3.05), TRIM)
	_box(g, "Crate", Vector3(-0.45, 16.5, z1 + 2.58), Vector3(0.45, 17.4, z1 + 3.48), WOOD)


func _group(node_name: String) -> Node3D:
	var g := Node3D.new()
	g.name = node_name
	add_child(g)
	return g


func _box(parent: Node3D, node_name: String, lo: Vector3, hi: Vector3, col: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	var b := BoxMesh.new()
	b.size = hi - lo
	m.mesh = b
	m.material_override = _mat(col)
	m.position = (lo + hi) * 0.5
	parent.add_child(m)
	return m


## A square bar of `thick` from a to b (braces and tie rods).
func _beam(parent: Node3D, node_name: String, a: Vector3, b: Vector3, thick: float, col: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	var bm := BoxMesh.new()
	bm.size = Vector3(thick, thick, a.distance_to(b))
	m.mesh = bm
	m.material_override = _mat(col)
	parent.add_child(m)
	m.position = (a + b) * 0.5
	m.basis = Basis.looking_at(b - a, Vector3.RIGHT if absf((b - a).normalized().y) > 0.99 else Vector3.UP)
	return m


func _mat(col: Color) -> StandardMaterial3D:
	if not _mats.has(col):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.85
		_mats[col] = m
	return _mats[col]
