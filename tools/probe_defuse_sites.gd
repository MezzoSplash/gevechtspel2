extends Node3D
## #161 Defuse site placement probe (manual, not a check). Loads each Defuse map, bakes its navmesh
## like the game does and measures sites with tools/defuse_site_metrics.gd (one line per site: walk
## times, head start, plant area, cover, sightlines, spawn sight, entrance arcs).
##   godot --headless --path . res://tools/probe_defuse_sites.tscn                      # the current sites
##   ... -- --map quay --try x,y,z[,r] [--try ...]                                       # any point
##   ... -- --map quay --search [--step 3] [--top 12]                                    # best pairs
##   ... -- --map quay --grid 2                     # the defenders' head start per cell, a map of it
##   ... -- --map quay --walk "x,y,z;x,y,z"         # one navmesh leg, e.g. a surf's foot to a site
## The search scores every standable cell of the defenders' half on its own (lead, ways in, cover,
## long sightlines, spawn sight) and then every pair (lead and choice balance, rotation, distance
## apart), and prints the best pairs. It is a guide: look at a pair (tools/shot_defuse_sites) before
## moving a site, then run tools/check_defuse_sites.
const M := preload("res://tools/defuse_site_metrics.gd")
const R := 4.5 # radius of a candidate site
const LEAD_AIM := 4.0 # s: the defenders' head start a site is scored against
const ROTATE_AIM := 6.5 # s: the defenders' rotation a pair is scored against
var space: PhysicsDirectSpaceState3D
var nav: RID


func _ready() -> void:
	space = get_world_3d().direct_space_state
	var args := OS.get_cmdline_user_args()
	var only := &""
	var tries: Array = []
	var search := false
	var grid_step := 0.0
	var walks: Array = [] # "x,y,z;x,y,z": the navmesh walk between two points, for route estimates
	var step := 3.0
	var top := 12
	for i in args.size():
		var nxt := args[i + 1] if i + 1 < args.size() else ""
		match args[i]:
			"--map":
				only = StringName(nxt)
			"--try":
				tries.append(nxt)
			"--search":
				search = true
			"--step":
				step = float(nxt)
			"--top":
				top = int(nxt)
			"--grid":
				grid_step = float(nxt)
			"--walk":
				walks.append(nxt)
	for map_id in Maps.ORDER:
		if (only != &"" and map_id != only) or (only == &"" and not Defuse.available(map_id)):
			continue
		await _load(map_id)
		print("==== %s" % map_id)
		var sites: Array = Maps.bomb_sites(map_id)
		var ms: Array = []
		for s in sites:
			var m := M.measure(space, nav, map_id, s.pos, float(s.radius))
			ms.append(m)
			print("  " + M.line("site " + str(s.name), m))
			for e in M.seeing_spawns(space, map_id, s.pos, float(s.radius)):
				print("    seen from %s spawn %s" % ["attackers'" if int(e[0]) == 0 else "defenders'", str(e[1])])
		if ms.size() >= 2:
			var p := M.pair(nav, ms[0], ms[1])
			print("  pair: rotate %.1f s, apart %.0f m, lead gap %.1f s, choice gap %.1f s, score %.2f" % [
				float(p.rotate), float(p.apart), float(p.lead_gap), float(p.choice_gap), _pair_score(ms[0], ms[1], p)])
		for t in tries:
			var v: PackedStringArray = (t as String).split(",")
			var r := float(v[3]) if v.size() > 3 else R
			var at := Vector3(float(v[0]), float(v[1]), float(v[2]))
			var m := M.measure(space, nav, map_id, at, r)
			print("  " + M.line("try", m) + "  score %.2f" % _site_score(m))
			for e in M.seeing_spawns(space, map_id, at, r):
				print("    seen from %s spawn %s" % ["attackers'" if int(e[0]) == 0 else "defenders'", str(e[1])])
		for w in walks:
			var ends: PackedStringArray = (w as String).split(";")
			var a := _vec(ends[0])
			var b := _vec(ends[1])
			var d := M.walk(nav, a, b)
			print("  walk %s -> %s: %.0f m, %.1f s (attackers' yard -> start %.1f s)" % [a, b, d, d / M.sprint(), M.walk_avg(nav, M.yard(map_id, 0), a) / M.sprint()])
		if grid_step > 0.0:
			_grid(map_id, grid_step)
		if search:
			await _search(map_id, step, top)
		_unload()
	get_tree().quit()


var _map: Node3D


func _load(map_id: StringName) -> void:
	_map = (load(str(Maps.info(map_id).scene)) as PackedScene).instantiate() as Node3D
	add_child(_map)
	for i in 3:
		await get_tree().physics_frame
	nav = get_world_3d().navigation_map
	var ready: bool = await M.bake_nav(get_tree(), _map, map_id, nav)
	print("  nav ready: %s" % str(ready))


func _unload() -> void:
	remove_child(_map)
	_map.free()


## Lower is better. Hard faults (a spawn sees it, a spawn in the blast, no floor) cost 100.
func _site_score(m: Dictionary) -> float:
	if not bool(m.floor) or float(m.ring) < M.RING_FLOOR or float(m.spawn_dist) < M.SPAWN_CLEAR or not m.has("att_arcs"):
		return 100.0
	if bool(m.seen_centre) or float(m.seen_share) > M.SEEN_MAX:
		return 100.0
	var s := pow((float(m.lead) - LEAD_AIM) / 1.5, 2.0) + 8.0 * float(m.seen_share)
	var arcs := int(m.att_arcs)
	s += 2.0 if arcs <= 1 else (0.5 * float(arcs - 3) if arcs > 3 else 0.0)
	var deg := float(m.att_deg)
	s += pow((deg - 150.0) / 60.0, 2.0) if deg > 150.0 else (1.0 if deg < 40.0 else 0.0)
	s += 3.0 if int(m.def_own) == 0 else 0.0
	s += pow((float(m.cover) - 0.45) / 0.2, 2.0)
	s += 3.0 * float(m.long_share)
	return s


func _pair_score(a: Dictionary, b: Dictionary, p: Dictionary) -> float:
	if float(p.apart) < M.APART_MIN or float(p.rotate) == INF:
		return 100.0
	var s := _site_score(a) + _site_score(b)
	s += pow(float(p.lead_gap) / 0.75, 2.0)
	s += pow(float(p.choice_gap) / 1.5, 2.0)
	s += pow((float(p.rotate) - ROTATE_AIM) / 2.0, 2.0)
	return s


## A map of the defenders' half, one character per cell on the lowest standable floor (ground level):
## '.' no room for a site, 'x' inside the blast of a spawn, 'S' a spawn sees it, '#' unreachable,
## else the defenders' head start in whole seconds ('0'..'9', '-' when the attackers are there first).
func _grid(map_id: StringName, step: float) -> void:
	print("  GRID %s step %.0f, x -44..44 left to right, z from -60 down to 8" % [map_id, step])
	var header := "        "
	var x := -44.0
	while x <= 44.0:
		header += "|" if is_zero_approx(fmod(absf(x), 10.0)) else " "
		x += step
	print(header)
	var z := -60.0
	while z <= 8.0:
		var row := ""
		x = -44.0
		while x <= 44.0:
			var fl: Array = M.floors_at(space, x, z)
			if fl.is_empty():
				row += " "
			else:
				var c: Vector3 = fl[fl.size() - 1]
				if M.ring_floor(space, c, R * 0.7) < M.RING_FLOOR:
					row += "."
				elif M.spawn_distance(map_id, c) < M.SPAWN_CLEAR:
					row += "x"
				elif bool(M.seen_share(space, map_id, c, R).seen_centre) or float(M.seen_share(space, map_id, c, R).seen_share) > M.SEEN_MAX:
					row += "S"
				else:
					var m := M.measure(space, nav, map_id, c, R, false)
					var lead := float(m.lead)
					row += "#" if is_nan(lead) or absf(lead) == INF else ("-" if lead < 0.0 else str(clampi(int(lead), 0, 9)))
			x += step
		print("  %6.1f %s" % [z, row])
		z += step


## Every standable cell of the defenders' half (z < 6) on every floor of its column, scored alone,
## then the best pairs among the best cells.
func _search(map_id: StringName, step: float, top: int) -> void:
	var cands: Array = []
	var x := -48.0
	while x <= 48.0:
		var z := -60.0
		while z <= 6.0:
			for f in M.floors_at(space, x, z):
				var c: Vector3 = f
				if M.ring_floor(space, c, R * 0.7) < M.RING_FLOOR or M.spawn_distance(map_id, c) < M.SPAWN_CLEAR:
					continue
				var cheap := M.measure(space, nav, map_id, c, R, false)
				if float(cheap.lead) < M.LEAD_MIN - 0.5 or float(cheap.lead) > M.LEAD_MAX + 1.0:
					continue
				cands.append(c)
			z += step
		x += step
	print("  search: %d candidate cells" % cands.size())
	var scored: Array = []
	for c in cands:
		var m := M.measure(space, nav, map_id, c, R)
		m["score"] = _site_score(m)
		if float(m.score) < 100.0:
			scored.append(m)
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.score) < float(b.score))
	print("  best single sites:")
	for i in mini(top, scored.size()):
		print("    %.2f  %s" % [float(scored[i].score), M.line("", scored[i])])
	var pool := scored.slice(0, mini(80, scored.size()))
	var pairs: Array = []
	for i in pool.size():
		for j in range(i + 1, pool.size()):
			var p := M.pair(nav, pool[i], pool[j])
			var sc := _pair_score(pool[i], pool[j], p)
			if sc < 100.0:
				pairs.append([sc, pool[i], pool[j], p])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	print("  best pairs:")
	for i in mini(top, pairs.size()):
		var e: Array = pairs[i]
		print("    %.2f  rotate %.1f s apart %.0f m lead gap %.1f choice gap %.1f" % [float(e[0]), float(e[3].rotate), float(e[3].apart), float(e[3].lead_gap), float(e[3].choice_gap)])
		print("      " + M.line("A", e[1]))
		print("      " + M.line("B", e[2]))


func _vec(t: String) -> Vector3:
	var v := t.split(",")
	return Vector3(float(v[0]), float(v[1]), float(v[2]))
