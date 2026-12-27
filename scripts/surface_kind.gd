class_name SurfaceKind
extends RefCounted
## #528 point 3: what a bullet hit, so ImpactMarks can pick the mark, the debris and the sound.
## Read from the collider's material, in this order:
##   1. metadata `surface` on the material (&"stone", &"metal", &"wood"), for an explicit tag;
##   2. the material's id in the map scene (`Mat_steel`, `Mat_plank`, ...), split on "_";
##   3. world_paint pattern 3 (ribs) or 4 (roof sheets), or metallic >= METALLIC: metal;
##   4. otherwise stone (concrete, brick, plaster, asphalt).
## Maps need no edits: their material ids already say what they are. Results are cached per material.
## The maps are one CSGCombiner3D (`Arena`) with all walls as children, so the collider alone says
## nothing: the hit point and normal pick the child whose face the bullet landed on.

enum { STONE, METAL, WOOD }

const METALLIC := 0.3
const METAL_WORDS: Array[String] = ["steel", "container", "ac", "van", "car", "truck", "tank", "ladle", "ingot", "metal"]
const WOOD_WORDS: Array[String] = ["wood", "plank", "boat", "crate", "timber"]
const NAMES: Array[StringName] = [&"stone", &"metal", &"wood"]
const FACE_EPS := 0.03 # metres: how close a hit must be to a child's face

static var _cache := {}
static var _parts := {} # CSG root instance id -> Array of [inverse transform, local AABB, material]


static func of(collider: Object, pos := Vector3.INF, normal := Vector3.ZERO) -> int:
	return of_cached(material_of(collider, pos, normal))


static func of_cached(mat: Material) -> int:
	if mat == null:
		return STONE
	var key := mat.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	var kind := of_material(mat)
	_cache[key] = kind
	return kind


## Water keeps no hole.
static func keeps_mark(mat: Material) -> bool:
	return mat == null or not "water" in mat.resource_scene_unique_id.to_lower().split("_", false)


static func of_material(mat: Material) -> int:
	if mat.has_meta(&"surface"):
		var i := NAMES.find(StringName(mat.get_meta(&"surface")))
		if i >= 0:
			return i
	for word in mat.resource_scene_unique_id.to_lower().split("_", false):
		if word in METAL_WORDS:
			return METAL
		if word in WOOD_WORDS:
			return WOOD
	if mat is ShaderMaterial:
		var pattern = mat.get_shader_parameter(&"pattern")
		if pattern is int and (pattern == 3 or pattern == 4):
			return METAL
		var metallic = mat.get_shader_parameter(&"metallic")
		if metallic is float and metallic >= METALLIC:
			return METAL
	elif mat is BaseMaterial3D and (mat as BaseMaterial3D).metallic >= METALLIC:
		return METAL
	return STONE


## The material the player sees on a ray's collider: a CSG shape's own material, or the mesh that a
## StaticBody3D belongs to (its parent or its first MeshInstance3D child).
static func material_of(collider: Object, pos := Vector3.INF, normal := Vector3.ZERO) -> Material:
	if collider is CSGShape3D:
		var csg := collider as CSGShape3D
		if csg.material_override:
			return csg.material_override
		if &"material" in csg and csg.get(&"material"):
			return csg.get(&"material") as Material
		if pos.is_finite() and csg.get_child_count() > 0:
			return _child_material(csg, pos, normal)
		return null
	if collider is Node:
		var node := collider as Node
		var mesh := node.get_parent() as MeshInstance3D
		if mesh == null:
			for child in node.get_children():
				if child is MeshInstance3D:
					mesh = child
					break
		if mesh and mesh.mesh and mesh.mesh.get_surface_count() > 0:
			return mesh.get_active_material(0)
	return null


## The child of a CSG root whose face holds `pos` (facing `normal`); else the smallest child box that
## holds it. Subtracted shapes are skipped: they cut holes and leave the wall's own material.
static func _child_material(root: CSGShape3D, pos: Vector3, normal: Vector3) -> Material:
	var key := root.get_instance_id()
	if not _parts.has(key):
		if _parts.size() > 8:
			_parts.clear()
		var parts: Array = []
		for node in root.find_children("*", "CSGShape3D", true, false):
			var c := node as CSGShape3D
			if c.operation == CSGShape3D.OPERATION_SUBTRACTION:
				continue
			var m := c.material_override
			if m == null and &"material" in c:
				m = c.get(&"material") as Material
			if m:
				parts.append([c.global_transform.affine_inverse(), local_box(c), m])
		_parts[key] = parts
	# A small piece set flush into a big slab (a deck in the street, a spawn pad on a roof) shares its
	# face, so of all matching faces the smallest shape wins.
	var best: Material = null
	var best_size := INF
	var best_face := false
	for part in _parts[key]:
		var inv: Transform3D = part[0]
		var box: AABB = (part[1] as AABB).grow(FACE_EPS)
		var p := inv * pos
		if not box.has_point(p):
			continue
		var on_face := false
		if normal != Vector3.ZERO:
			var n := (inv.basis * normal).normalized()
			var axis := n.abs().max_axis_index()
			var face: float = box.end[axis] if n[axis] > 0.0 else box.position[axis]
			on_face = absf(p[axis] - face) <= FACE_EPS * 2.0
		if best_face and not on_face:
			continue
		var size := box.get_volume()
		if (on_face and not best_face) or size < best_size:
			best_size = size
			best = part[2]
			best_face = on_face
	return best


## A CSG child's own box in its local space (a child shape has no mesh of its own to ask).
static func local_box(c: CSGShape3D) -> AABB:
	if c is CSGBox3D:
		var size := (c as CSGBox3D).size
		return AABB(-size * 0.5, size)
	if c is CSGCylinder3D:
		var cyl := c as CSGCylinder3D
		return AABB(Vector3(-cyl.radius, -cyl.height * 0.5, -cyl.radius), Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0))
	if c is CSGPolygon3D:
		var poly := c as CSGPolygon3D
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for v in poly.polygon:
			lo = lo.min(v)
			hi = hi.max(v)
		if lo.is_finite():
			# Depth mode extrudes along z; both directions, so the box is never too small.
			return AABB(Vector3(lo.x, lo.y, -poly.depth), Vector3(hi.x - lo.x, hi.y - lo.y, poly.depth * 2.0))
	return c.get_aabb()
