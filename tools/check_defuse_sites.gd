extends Node3D
## #161: every map's Defuse bomb sites must be somewhere a round can be played. Per site: floor under
## its centre at its height, a body fits there, most of the site is floor you can stand on, it lies on
## the defenders' (-Z) half, and the navmesh walks to it from both yards; the defenders get there first
## and the attackers not absurdly later. The two sites are far enough apart to need a rotation.
##   godot --headless --path . res://tools/check_defuse_sites.tscn
## Placing a site: `-- --map quay --try x,y,z [--try ...]` prints the same numbers for any point, and
## `--grid x0,z0,x1,z1,step` prints the defenders' share of the walk for every standable cell.
const MIN_APART := 20.0 # m between A and B
const DEF_LEAD := 0.85 # the defenders' walk is at most this share of the attackers'
const ATT_MAX := 2.6 # and the attackers' at most this many times the defenders'
const RING_FLOOR := 0.7 # share of the ring at 70% of the radius that must be floor at the site's height
var fails := 0
var space: PhysicsDirectSpaceState3D


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	space = get_world_3d().direct_space_state
	var args := OS.get_cmdline_user_args()
	var only := &""
	var tries: Array[Vector3] = []
	var grid := PackedFloat32Array()
	for i in args.size():
		if args[i] == "--grid" and i + 1 < args.size():
			for v in args[i + 1].split(","):
				grid.append(float(v))
		if args[i] == "--map" and i + 1 < args.size():
			only = StringName(args[i + 1])
		elif args[i] == "--try" and i + 1 < args.size():
			var p := args[i + 1].split(",")
			tries.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	var with_sites := 0
	for map_id in Maps.ORDER:
		if only != &"" and map_id != only:
			continue
		var sites: Array = Maps.bomb_sites(map_id)
		if sites.is_empty() and tries.is_empty() and grid.size() < 5:
			print("  -- %s has no bomb sites (Defuse not offered there)" % map_id)
			continue
		with_sites += 1
		await _check_map(map_id, sites, tries, grid)
	_ok(with_sites > 0 and (only != &"" or Defuse.available(&"quay")), "Defuse is offered on Quay")
	print("DEFUSE SITES CHECK: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _check_map(map_id: StringName, sites: Array, tries: Array[Vector3], grid: PackedFloat32Array) -> void:
	var map := (load(str(Maps.info(map_id).scene)) as PackedScene).instantiate() as Node3D
	add_child(map)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame
	var nav_map := await _bake(map, Maps.team_spawns(map_id, 0)[0])
	var att_from: Array = _yard(map_id, 0)
	var def_from: Array = _yard(map_id, 1)
	for t in tries:
		var a := _walk_avg(nav_map, att_from, t)
		var d := _walk_avg(nav_map, def_from, t)
		print("  TRY %s %s: floor %s, ring %.0f%% (r 4), attackers %.0f m, defenders %.0f m" % [
			map_id, t, str(_floor_at(t)), _ring_floor(t, 4.0) * 100.0, a, d])
	if grid.size() >= 5:
		_print_grid(map_id, nav_map, grid, att_from, def_from)
	if sites.size() >= 2:
		var apart := (sites[0].pos as Vector3).distance_to(sites[1].pos)
		_ok(apart >= MIN_APART, "%s: A and B %.0f m apart" % [map_id, apart])
	for s in sites:
		var at: Vector3 = s.pos
		var r := float(s.radius)
		var tag := "%s site %s %s" % [map_id, s.name, at]
		_ok(_floor_at(at), "%s: floor under the centre at its height" % tag)
		_ok(_body_fits(at), "%s: a body fits on it" % tag)
		var ring := _ring_floor(at, r * 0.7)
		_ok(ring >= RING_FLOOR, "%s: %.0f%% of the ring at 0.7 r is floor" % [tag, ring * 100.0])
		_ok(r >= 2.5 and r <= 6.0, "%s: radius %.1f m" % [tag, r])
		_ok(at.z < 5.0, "%s: on the defenders' half" % tag)
		var a := _walk_avg(nav_map, att_from, at)
		var d := _walk_avg(nav_map, def_from, at)
		_ok(a < INF and d < INF, "%s: walkable from both yards (attackers %.0f m, defenders %.0f m)" % [tag, a, d])
		if a < INF and d < INF:
			_ok(d <= a * DEF_LEAD and a <= d * ATT_MAX, "%s: defenders there first (%.2f of the attackers' walk)" % [tag, d / a])
	remove_child(map)
	map.free()
	await get_tree().process_frame


## The middle four spawns of a yard: where a team starts on average, not its corner.
func _yard(map_id: StringName, side: int) -> Array:
	var all: Array = Maps.team_spawns(map_id, side)
	var out: Array = []
	for i in [1, 2, 3, 4]:
		out.append(all[mini(i, all.size() - 1)])
	return out


func _walk_avg(nav_map: RID, from: Array, to: Vector3) -> float:
	var sum := 0.0
	for f in from:
		var w := _walk(nav_map, f, to)
		if w == INF:
			return INF
		sum += w
	return sum / float(from.size())


## One character per cell: '.' no floor to stand on, '#' standable but unreachable, else the
## defenders' share of the walk in tenths (3 = they walk 30% of what the attackers walk).
func _print_grid(map_id: StringName, nav_map: RID, g: PackedFloat32Array, att: Array, def: Array) -> void:
	print("  GRID %s x %.0f..%.0f z %.0f..%.0f step %.0f" % [map_id, g[0], g[2], g[1], g[3], g[4]])
	var z := g[1]
	while z <= g[3]:
		var line := ""
		var x := g[0]
		while x <= g[2]:
			var top := _top_floor(Vector3(x, 30, z))
			if top == Vector3.INF or _ring_floor(top, 3.0) < 0.7:
				line += "."
			else:
				var a := _walk_avg(nav_map, att, top)
				var d := _walk_avg(nav_map, def, top)
				line += "#" if a == INF or d == INF else str(clampi(roundi(d / a * 10.0), 0, 9))
			x += g[4]
		print("  %6.1f %s" % [z, line])
		z += g[4]


func _top_floor(from: Vector3) -> Vector3:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 40, 0)))
	if hit.is_empty() or (hit.normal as Vector3).y < 0.8:
		return Vector3.INF
	return hit.position


func _floor_at(at: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at - Vector3.UP * 0.6)
	var hit := space.intersect_ray(q)
	return not hit.is_empty() and absf((hit.position as Vector3).y - at.y) < 0.35 and (hit.normal as Vector3).y > 0.8


func _body_fits(at: Vector3) -> bool:
	var body := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.5
	body.shape = sphere
	body.transform = Transform3D(Basis(), at + Vector3.UP * 1.0)
	return space.intersect_shape(body, 1).is_empty()


## Share of 16 points on a ring of `r` around `at` that are floor at the site's height (± 0.35 m)
## with headroom: a site is a place to stand, not a ledge with a box in the middle.
func _ring_floor(at: Vector3, r: float) -> float:
	var ok := 0
	for i in 16:
		var a := TAU * float(i) / 16.0
		var p := at + Vector3(cos(a) * r, 0, sin(a) * r)
		if _floor_at(p) and _body_fits(p):
			ok += 1
	return float(ok) / 16.0


## Path length on the navmesh from `from` to `to`; INF when the path does not end on `to`.
func _walk(nav_map: RID, from: Vector3, to: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(nav_map, from, to, true)
	if path.is_empty():
		return INF
	var snap := NavigationServer3D.map_get_closest_point(nav_map, to)
	if path[path.size() - 1].distance_to(snap) > 0.6 or snap.distance_to(to) > 1.6:
		return INF
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


## Bakes this map's navmesh the way the game does (NavBaker) and waits until the server has it.
func _bake(map: Node3D, from: Vector3) -> RID:
	var nav_map := get_world_3d().navigation_map
	var region := map.get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	if region == null:
		return nav_map
	NavBaker.bake(map)
	var nav := region.navigation_mesh
	var start := Time.get_ticks_msec()
	var beat := 0
	while Time.get_ticks_msec() - start < 25000:
		await get_tree().physics_frame
		beat += 1
		if NavigationServer3D.map_get_iteration_id(nav_map) > 0 \
				and NavigationServer3D.map_get_closest_point(nav_map, from) != Vector3.ZERO:
			break
		if beat % 60 == 0:
			region.navigation_mesh = nav
			NavigationServer3D.map_force_update(nav_map)
	return nav_map
