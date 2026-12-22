extends Node3D
## #593 mantle probe (manual, not a check): which spots of a map become reachable on foot with a pull-up.
## Floods every standable spot (0.5 m grid) from the spawns with walking, dropping and jumping, once with
## the plain jump and once with the jump plus the mantle's reach, and prints the difference in clusters.
## Surfs, wallruns, wall jumps and the grapple are not modelled: a "new" spot may already be reachable
## with one of those, so read the list as an upper bound.
##   godot --headless --path . res://tools/probe_mantle.tscn -- --map quay [--reach 0.16]
const CELL := 0.5
const OFF := 0.13 # m: keeps the grid off the walls' own planes
const JUMP := 1.8 # m: the highest top a sprint jump gets on without the mantle (measured)
const GAP := 5.5 # m: a sprint jump over a gap that also goes up
const EYE := 0.9
const LAYERS := 12
const BOX := AABB(Vector3(-60, -8, -75), Vector3(120, 32, 150)) # around every map

var space: PhysicsDirectSpaceState3D
var nodes: Array[Vector3] = []
var cells: Dictionary = {} # Vector2i -> Array[int]
var kill_y := -100.0
var came_from: PackedInt32Array # per spot: the spot the last flood entered it from
var order: PackedInt32Array # and when


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var map_id := &"quay"
	var reach := 0.16 # and with it: 1.96 m
	for i in args.size() - 1:
		if args[i] == "--map":
			map_id = StringName(args[i + 1])
		elif args[i] == "--reach":
			reach = float(args[i + 1])
	var map := (load(str(Maps.info(map_id).scene)) as PackedScene).instantiate() as Node3D
	add_child(map)
	for i in 3:
		await get_tree().physics_frame
	space = get_world_3d().direct_space_state
	kill_y = float(Maps.info(map_id).get("kill_y", -100.0))
	_sample()
	var start: Array[int] = []
	for at: Vector3 in Maps.team_spawns(map_id, 0) + Maps.team_spawns(map_id, 1) + Maps.ffa_spawns(map_id):
		var n := _nearest(at)
		if n >= 0:
			start.append(n)
	var old := _flood(start, JUMP)
	var now := _flood(start, JUMP + reach)
	var fresh: Array[int] = []
	for i in nodes.size():
		if now[i] and not old[i]:
			fresh.append(i)
	print("==== %s reach %.2f: %d spots, %d starts, %d reachable by jumping, %d more with the mantle" % [
		map_id, reach, nodes.size(), start.size(), old.count(1), fresh.size()])
	_clusters(fresh)
	# Tops you can stand on today only by a way around, and now straight from the floor beside them.
	var direct: Array[int] = []
	for i in nodes.size():
		if not old[i]:
			continue
		var lowest := INF
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				for j: int in cells.get(_cell(nodes[i]) + Vector2i(dx, dz), []):
					var up := nodes[i].y - nodes[j].y
					if old[j] and up > JUMP - 0.02 and _clear(nodes[j], nodes[i]):
						lowest = minf(lowest, up)
						came_from[i] = j
		if lowest <= JUMP + reach:
			direct.append(i)
	print("  %d spots now also straight up from beside them:" % direct.size())
	order.fill(0)
	_clusters(direct)
	get_tree().quit()


## Every spot a crouched pawn fits, on every layer.
func _sample() -> void:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 0.98
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = cap
	sq.collision_mask = 1
	for ix in range(floori(BOX.position.x / CELL), ceili(BOX.end.x / CELL) + 1):
		for iz in range(floori(BOX.position.z / CELL), ceili(BOX.end.z / CELL) + 1):
			var top := BOX.end.y + 1.0
			for l in LAYERS:
				var q := PhysicsRayQueryParameters3D.create(Vector3(ix * CELL + OFF, top, iz * CELL + OFF),
					Vector3(ix * CELL + OFF, BOX.position.y - 1.0, iz * CELL + OFF), 1)
				q.hit_back_faces = false
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					break
				var at: Vector3 = hit.position
				top = at.y - 0.05
				if (hit.normal as Vector3).y < 0.707 or at.y < kill_y:
					continue
				var lift := 0.06 + 0.4 * (1.0 / (hit.normal as Vector3).y - 1.0)
				sq.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (0.49 + lift))
				if not space.intersect_shape(sq, 1).is_empty():
					continue
				var key := Vector2i(ix, iz)
				if not cells.has(key):
					cells[key] = []
				cells[key].append(nodes.size())
				nodes.append(at)


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi((p.x - OFF) / CELL), roundi((p.z - OFF) / CELL))


func _nearest(p: Vector3) -> int:
	var best := -1
	var bd := 2.0
	var c := _cell(p)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for i: int in cells.get(c + Vector2i(dx, dz), []):
				var d := nodes[i].distance_to(p)
				if d < bd:
					bd = d
					best = i
	return best


func _flood(start: Array[int], up: float) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(nodes.size())
	came_from.resize(nodes.size())
	came_from.fill(-1)
	order.resize(nodes.size())
	var queue: Array[int] = start.duplicate()
	for i in queue:
		seen[i] = 1
	var r := int(GAP / CELL)
	var head := 0
	while head < queue.size():
		var a := queue[head]
		head += 1
		var pa := nodes[a]
		var ca := _cell(pa)
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) > 3 and (dx % 2 != 0 or dz % 2 != 0):
					continue # far jumps: every other spot is enough
				for b: int in cells.get(ca + Vector2i(dx, dz), []):
					if seen[b]:
						continue
					var pb := nodes[b]
					if pb.y - pa.y > up or not _clear(pa, pb):
						continue
					seen[b] = 1
					came_from[b] = a
					order[b] = queue.size()
					queue.append(b)
	return seen


## Straight up to over the higher of the two, across, and down.
func _clear(a: Vector3, b: Vector3) -> bool:
	var y := maxf(a.y, b.y) + EYE
	var pts := [a + Vector3.UP * 0.1, Vector3(a.x, y, a.z), Vector3(b.x, y, b.z), b + Vector3.UP * 0.1]
	for i in 3:
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(pts[i], pts[i + 1], 1)).is_empty():
			return false
	return true


func _clusters(fresh: Array[int]) -> void:
	var left := {}
	for i in fresh:
		left[i] = true
	var out: Array = []
	for i in fresh:
		if not left.has(i):
			continue
		left.erase(i)
		var group: Array[int] = [i]
		var h := 0
		while h < group.size():
			var p := nodes[group[h]]
			h += 1
			var c := _cell(p)
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for j: int in cells.get(c + Vector2i(dx, dz), []):
						if left.has(j) and absf(nodes[j].y - p.y) < 0.6:
							left.erase(j)
							group.append(j)
		var b := AABB(nodes[group[0]], Vector3.ZERO)
		var first := group[0]
		for j in group:
			b = b.expand(nodes[j])
			if order[j] < order[first]:
				first = j
		out.append([group.size(), b, nodes[first], nodes[came_from[first]]])
	out.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for o: Array in out.slice(0, 60):
		var b: AABB = o[1]
		print("  %4d spots  y %.1f..%.1f  x %.0f..%.0f  z %.0f..%.0f  via (%.1f, %.1f, %.1f), %.2f m up" % [
			o[0], b.position.y, b.end.y, b.position.x, b.end.x, b.position.z, b.end.z,
			o[3].x, o[3].y, o[3].z, o[2].y - o[3].y])
