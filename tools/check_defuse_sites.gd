extends Node3D
## #161: every map's Defuse bomb sites must make a fair round, with the bounds of
## tools/defuse_site_metrics.gd (which measures, and explains the bounds). Per site: floor under its
## centre at its height with a body's room, most of its ring floor, a radius of 2.5..6 m, on the
## defenders' (-Z) half, walkable from both yards, the defenders there first by LEAD_MIN..LEAD_MAX s,
## enough floor to plant on, the attackers coming in over more than one narrow door, no spawn seeing
## its centre or more than SEEN_MAX of it, and no spawn inside the blast. Per pair: A and B apart, a
## defender rotation of ROTATE_MIN..ROTATE_MAX s, the same head start on A and on B (LEAD_BALANCE),
## the attackers' walk to A and to B alike (CHOICE_BALANCE) and about as much to plant on at each.
##   godot --headless --path . res://tools/check_defuse_sites.tscn [-- --map quay]
## Placing or moving a site: tools/probe_defuse_sites (any point, a search, a grid) and
## tools/shot_defuse_sites (a picture with the routes).
const M := preload("res://tools/defuse_site_metrics.gd")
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
	for i in args.size():
		if args[i] == "--map" and i + 1 < args.size():
			only = StringName(args[i + 1])
	var with_sites := 0
	for map_id in Maps.ORDER:
		if only != &"" and map_id != only:
			continue
		var sites: Array = Maps.bomb_sites(map_id)
		if sites.is_empty():
			print("  -- %s has no bomb sites (Defuse not offered there)" % map_id)
			continue
		with_sites += 1
		await _check_map(map_id, sites)
	_ok(with_sites > 0 and (only != &"" or Defuse.available(&"quay")), "Defuse is offered on Quay")
	print("DEFUSE SITES CHECK: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _check_map(map_id: StringName, sites: Array) -> void:
	var map := (load(str(Maps.info(map_id).scene)) as PackedScene).instantiate() as Node3D
	add_child(map)
	for i in 3:
		await get_tree().physics_frame
	var nav := get_world_3d().navigation_map
	var ready: bool = await M.bake_nav(get_tree(), map, map_id, nav)
	_ok(ready, "%s: the navmesh walks from yard to yard" % map_id)
	_ok(sites.size() == 2, "%s: two sites (%d)" % [map_id, sites.size()])
	var ms: Array = []
	for s in sites:
		var m := M.measure(space, nav, map_id, s.pos, float(s.radius))
		ms.append(m)
		print("  " + M.line("%s %s" % [map_id, s.name], m))
		_check_site("%s site %s %s" % [map_id, s.name, s.pos], m)
	if ms.size() == 2 and bool(ms[0].has("att_arcs")) and bool(ms[1].has("att_arcs")):
		_check_pair(map_id, ms[0], ms[1])
	remove_child(map)
	map.free()
	await get_tree().process_frame


func _check_site(tag: String, m: Dictionary) -> void:
	var at: Vector3 = m.pos
	var r := float(m.r)
	_ok(bool(m.floor), "%s: floor under the centre at its height, a body fits" % tag)
	_ok(float(m.ring) >= M.RING_FLOOR, "%s: %.0f%% of the ring at 0.7 r is floor" % [tag, float(m.ring) * 100.0])
	_ok(r >= 2.5 and r <= 6.0, "%s: radius %.1f m" % [tag, r])
	_ok(at.z < 5.0, "%s: on the defenders' half" % tag)
	_ok(float(m.area) >= M.AREA_MIN, "%s: %.0f m² to plant on (at least %.0f)" % [tag, float(m.area), M.AREA_MIN])
	var reach := float(m.d_att) < INF and float(m.d_def) < INF
	_ok(reach, "%s: walkable from both yards (attackers %.0f m, defenders %.0f m)" % [tag, float(m.d_att), float(m.d_def)])
	if not reach:
		return
	var lead := float(m.lead)
	_ok(lead >= M.LEAD_MIN and lead <= M.LEAD_MAX, "%s: the defenders are there %.1f s first (%.0f..%.0f s)" % [
		tag, lead, M.LEAD_MIN, M.LEAD_MAX])
	_ok(not bool(m.seen_centre) and float(m.seen_share) <= M.SEEN_MAX, "%s: no spawn sees it (%.0f%% of it seen, centre %s)" % [
		tag, float(m.seen_share) * 100.0, "seen" if bool(m.seen_centre) else "hidden"])
	_ok(float(m.spawn_dist) >= M.SPAWN_CLEAR, "%s: nearest spawn %.0f m, out of the %.0f m blast" % [
		tag, float(m.spawn_dist), Defuse.BLAST_RADIUS])
	_ok(float(m.att_deg) >= M.ATT_DEG_MIN, "%s: the attackers come in over %.0f° of its edge" % [tag, float(m.att_deg)])


func _check_pair(map_id: StringName, a: Dictionary, b: Dictionary) -> void:
	var p := M.pair(get_world_3d().navigation_map, a, b)
	_ok(float(p.apart) >= M.APART_MIN, "%s: A and B %.0f m apart" % [map_id, float(p.apart)])
	_ok(float(p.rotate) >= M.ROTATE_MIN and float(p.rotate) <= M.ROTATE_MAX, "%s: a defender rotates A-B in %.1f s (%.1f..%.0f)" % [
		map_id, float(p.rotate), M.ROTATE_MIN, M.ROTATE_MAX])
	_ok(float(p.lead_gap) <= M.LEAD_BALANCE, "%s: head start A %.1f s, B %.1f s" % [map_id, float(a.lead), float(b.lead)])
	_ok(float(p.choice_gap) <= M.CHOICE_BALANCE, "%s: the attackers walk to A in %.1f s, to B in %.1f s" % [
		map_id, float(a.t_att), float(b.t_att)])
	var ratio := minf(float(a.area), float(b.area)) / maxf(float(a.area), float(b.area))
	_ok(ratio >= M.AREA_RATIO, "%s: plant area A %.0f m², B %.0f m²" % [map_id, float(a.area), float(b.area)])
