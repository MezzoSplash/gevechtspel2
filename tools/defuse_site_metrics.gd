extends RefCounted
## #161 Defuse site metrics, shared by tools/check_defuse_sites (bounds) and tools/probe_defuse_sites
## (placement search). Measured on a loaded map's collision world and its baked navmesh, from the
## attackers' yard (Maps.team_spawns side 0, +Z) and the defenders' yard (side 1, -Z). Times are
## walking times at sprint speed along the navmesh (the routes bots take); the flank surfs that come
## down by A on Quay and Foundry are style routes, not shortcuts: yard -> roof -> ride is no faster
## than the walk (Foundry 5.1 s up the bunker + 2.6 s ride against a 6.9 s walk).
##
## What a fair site pair looks like (the numbers the check holds the maps to):
## - the defenders get to each site first, by LEAD_MIN..LEAD_MAX seconds, and by about the same
##   margin on A and B (LEAD_BALANCE), so neither site is the free one;
## - the attackers' walk to A and to B is about as long (CHOICE_BALANCE), so going A or B is a real
##   choice and not a default;
## - a defender rotation A<->B takes ROTATE_MIN..ROTATE_MAX seconds: long enough that a fake pulls
##   them off a site, short enough to retake inside the fuse;
## - about as much floor to plant on at A as at B (AREA_RATIO), and enough of it (AREA_MIN);
## - the attackers come onto a site over at least ATT_DEG_MIN degrees, not through one door;
## - no spawn sees a site's centre or more than SEEN_MAX of it, no spawn is inside the blast, and the
##   two sites lie well apart.
## Printed, not held: cover, long sightlines, the entrance arcs and the defenders' own door (they flip
## with half a metre, so they steer a search and do not gate a map).

const LEAD_MIN := 2.0 # s the defenders are there before the attackers, at the least ...
const LEAD_MAX := 6.0 # ... and at the most
const LEAD_BALANCE := 1.0 # s between A's and B's lead
const CHOICE_BALANCE := 1.5 # s between the attackers' walk to A and to B
const ROTATE_MIN := 3.5 # s for a defender from site to site (sprint 11.4 m/s: some 40 m and up)
const ROTATE_MAX := 9.0
const AREA_MIN := 35.0 # m² of floor to plant on
const AREA_RATIO := 0.8 # the smaller site's plant area over the larger's
const ATT_DEG_MIN := 60.0 # degrees of the site's edge the attackers come in over
const SPAWN_CLEAR := Defuse.BLAST_RADIUS + 2.0 # m from every spawn to a site: the blast never reaches a yard
const APART_MIN := Defuse.BLAST_RADIUS + 4.0 # m between A and B
const RING_FLOOR := 0.7 # share of a ring at 0.7 r that must be floor at the site's height
const SEEN_MAX := 0.25 # share of a site a spawn may see (an edge past a spawn wall), never its centre
const LONG_LINE := 35.0 # m: a sightline longer than this from the site is a long one
const COVER_REACH := 5.0 # m: a chest-height ray that hits something this close is cover
const GATE_STEPS := 36 # directions around a site for the entrance arcs
const GATE_DETOUR := 1.3 # a route through a gate may be this much longer than the best one


## Bakes `map`'s navmesh the way the game does (NavBaker) and waits until it really walks yard to yard:
## a map iteration alone can come a frame before the region. False when it never did (30 s).
static func bake_nav(tree: SceneTree, map: Node3D, map_id: StringName, nav: RID) -> bool:
	var region := map.get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	if region == null:
		return false
	NavBaker.bake(map)
	var from: Vector3 = Maps.team_spawns(map_id, 0)[0]
	var to: Vector3 = Maps.team_spawns(map_id, 1)[0]
	var start := Time.get_ticks_msec()
	var beat := 0
	while Time.get_ticks_msec() - start < 30000:
		await tree.physics_frame
		beat += 1
		if walk(nav, from, to) < INF:
			return true
		if beat % 60 == 0:
			region.navigation_mesh = region.navigation_mesh
			NavigationServer3D.map_force_update(nav)
	return false


static func sprint() -> float:
	return Player.SPRINT_SPEED


## Every spawn of a yard: a team starts spread over it, so its walk is the average.
static func yard(map_id: StringName, side: int) -> Array:
	return Maps.team_spawns(map_id, side).duplicate()


## Navmesh walk from `from` to `to` in metres; INF when the path does not end on `to`.
static func walk(nav: RID, from: Vector3, to: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(nav, from, to, true)
	if path.is_empty():
		return INF
	var snap := NavigationServer3D.map_get_closest_point(nav, to)
	if path[path.size() - 1].distance_to(snap) > 0.6 or snap.distance_to(to) > 1.6:
		return INF
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


static func walk_avg(nav: RID, from: Array, to: Vector3) -> float:
	var sum := 0.0
	for f in from:
		var w := walk(nav, f, to)
		if w == INF:
			return INF
		sum += w
	return sum / float(from.size())


## A spot where a body stands: floor within 0.35 m of `at` with a body's room above it.
static func is_floor(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at - Vector3.UP * 0.6))
	return not hit.is_empty() and absf((hit.position as Vector3).y - at.y) < 0.35 \
		and (hit.normal as Vector3).y > 0.8 and body_fits(space, hit.position)


static func body_fits(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.45
	q.shape = s
	q.transform = Transform3D(Basis(), at + Vector3.UP * 1.0)
	return space.intersect_shape(q, 1).is_empty()


## Every floor a body can stand on in the column at (x, z) between `top` and `bottom`, top first: a
## deck, the floor under it, a hall floor under its roof.
static func floors_at(space: PhysicsDirectSpaceState3D, x: float, z: float, top := 30.0, bottom := -6.0) -> Array:
	var out: Array = []
	var y := top
	for i in 8:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y, z), Vector3(x, bottom, z)))
		if hit.is_empty():
			break
		var p: Vector3 = hit.position
		if (hit.normal as Vector3).y > 0.8 and body_fits(space, p):
			out.append(p)
		y = p.y - 0.3
	return out


## Share of 16 points on a ring of `r` that are floor at the site's height.
static func ring_floor(space: PhysicsDirectSpaceState3D, c: Vector3, r: float) -> float:
	var ok := 0
	for i in 16:
		var a := TAU * float(i) / 16.0
		if is_floor(space, c + Vector3(cos(a) * r, 0, sin(a) * r)):
			ok += 1
	return float(ok) / 16.0


## Floor you can plant on, in m²: the share of a 0.5 m grid over the disc that is floor at the site's
## height with a body's room, times the disc. Walls and decks that cut into the disc do not count.
static func plant_area(space: PhysicsDirectSpaceState3D, c: Vector3, r: float) -> float:
	var ok := 0
	var all := 0
	var x := -r
	while x <= r:
		var z := -r
		while z <= r:
			if x * x + z * z <= r * r:
				all += 1
				if is_floor(space, c + Vector3(x, 0, z)):
					ok += 1
			z += 0.5
		x += 0.5
	return PI * r * r * float(ok) / float(maxi(all, 1))


## Cover on the site: share of chest-height rays from nine points on it that hit something within
## COVER_REACH. 0 is an open field (nothing to plant behind), 1 a closet (one door to hold).
static func cover(space: PhysicsDirectSpaceState3D, c: Vector3, r: float) -> float:
	var hits := 0
	var total := 0
	var pts: Array = [c]
	for i in 8:
		var a := TAU * float(i) / 8.0
		pts.append(c + Vector3(cos(a), 0, sin(a)) * r * 0.6)
	for p in pts:
		var eye: Vector3 = p + Vector3.UP * 1.1
		for k in 24:
			var a := TAU * float(k) / 24.0
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + Vector3(cos(a), 0, sin(a)) * COVER_REACH))
			total += 1
			if not hit.is_empty():
				hits += 1
	return float(hits) / float(total)


## Sightlines from the site's centre at eye height: the share of 72 directions that run free past
## LONG_LINE, and the longest.
static func sightlines(space: PhysicsDirectSpaceState3D, c: Vector3) -> Dictionary:
	var eye := c + Vector3.UP * 1.6
	var long := 0
	var longest := 0.0
	for k in 72:
		var a := TAU * float(k) / 72.0
		var to := eye + Vector3(cos(a), 0, sin(a)) * 140.0
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to))
		var free := eye.distance_to(hit.position) if not hit.is_empty() else 140.0
		longest = maxf(longest, free)
		if free > LONG_LINE:
			long += 1
	return {"long_share": float(long) / 72.0, "longest": longest}


## How many spawns (both yards) see the site: an eye at 1.6 m with a clear line to the site's centre
## or a point of its ring at 1.0 m.
static func seen_from_spawns(space: PhysicsDirectSpaceState3D, map_id: StringName, c: Vector3, r: float) -> int:
	return seeing_spawns(space, map_id, c, r).size()


## The spawns of seen_from_spawns, as [side, position].
static func seeing_spawns(space: PhysicsDirectSpaceState3D, map_id: StringName, c: Vector3, r: float) -> Array:
	var out: Array = []
	var marks: Array = [c]
	for i in 4:
		var a := TAU * float(i) / 4.0
		marks.append(c + Vector3(cos(a), 0, sin(a)) * r * 0.7)
	for side in 2:
		for s in Maps.team_spawns(map_id, side):
			var eye: Vector3 = s + Vector3.UP * 1.6
			for m in marks:
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, (m as Vector3) + Vector3.UP * 1.0)).is_empty():
					out.append([side, s])
					break
	return out


## Share of the site a spawn can see (25 points over the disc, 1.0 m up), and whether its centre is
## one of them. A corner of a site seen past the end of a spawn wall is an angle to clear; a site
## seen from a spawn is held from spawn.
static func seen_share(space: PhysicsDirectSpaceState3D, map_id: StringName, c: Vector3, r: float) -> Dictionary:
	var pts: Array = [c]
	for ring in [0.45, 0.9]:
		for i in 12:
			var a := TAU * float(i) / 12.0 + (0.26 if ring > 0.5 else 0.0)
			pts.append(c + Vector3(cos(a), 0, sin(a)) * r * ring)
	var eyes: Array = []
	for side in 2:
		for s in Maps.team_spawns(map_id, side):
			eyes.append((s as Vector3) + Vector3.UP * 1.6)
	var seen := 0
	var centre := false
	for i in pts.size():
		for eye in eyes:
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, (pts[i] as Vector3) + Vector3.UP * 1.0)).is_empty():
				seen += 1
				centre = centre or i == 0
				break
	return {"seen_share": float(seen) / float(pts.size()), "seen_centre": centre}


## Nearest spawn of either yard, in a straight line (the blast does not care about walls).
static func spawn_distance(map_id: StringName, c: Vector3) -> float:
	var best := INF
	for side in 2:
		for s in Maps.team_spawns(map_id, side):
			best = minf(best, c.distance_to(s))
	return best


## Entrance arcs: the directions a side comes onto the site from. A gate is a standable, navigable
## point on a ring just outside the site that walks straight onto it, on a route not much longer than
## that side's best; neighbouring gates make one arc. Two arcs are two ways in.
static func gates(space: PhysicsDirectSpaceState3D, nav: RID, c: Vector3, r: float, att: Array, def: Array, d_att: float, d_def: float) -> Dictionary:
	var att_on: Array = []
	var def_on: Array = []
	for k in GATE_STEPS:
		var a := TAU * float(k) / float(GATE_STEPS)
		var dir := Vector3(cos(a), 0, sin(a))
		var is_att := false
		var is_def := false
		for ring in [r + 4.0, r + 8.0]:
			var g := _gate_floor(space, nav, c + dir * ring, c.y)
			if g == Vector3.INF:
				continue
			var in_walk := walk(nav, g, c)
			if in_walk == INF or in_walk > c.distance_to(g) * 1.3 + 1.5:
				continue # a wall between: that is no way in from here
			if not is_att and walk_avg(nav, att, g) + in_walk <= d_att * GATE_DETOUR:
				is_att = true
			if not is_def and walk_avg(nav, def, g) + in_walk <= d_def * GATE_DETOUR:
				is_def = true
		att_on.append(is_att)
		def_on.append(is_def)
	var a_arcs := _arcs(att_on)
	var d_arcs := _arcs(def_on)
	# A defender arc that is not also the attackers' way in: their own door onto the site.
	var own: Array = []
	for k in GATE_STEPS:
		own.append(bool(def_on[k]) and not bool(att_on[k]))
	return {"att_arcs": a_arcs.size(), "att_deg": _deg(att_on), "def_arcs": d_arcs.size(), "def_deg": _deg(def_on),
		"def_own": _arcs(own).size(), "att_dirs": a_arcs, "def_dirs": d_arcs}


static func _gate_floor(space: PhysicsDirectSpaceState3D, nav: RID, p: Vector3, y: float) -> Vector3:
	var best := Vector3.INF
	for f in floors_at(space, p.x, p.z, y + 4.5, y - 5.5):
		if best == Vector3.INF or absf((f as Vector3).y - y) < absf(best.y - y):
			best = f
	if best == Vector3.INF:
		return best
	if NavigationServer3D.map_get_closest_point(nav, best).distance_to(best) > 0.8:
		return Vector3.INF
	return best


## Runs of true around the circle (wrapping), a one-step gap closed. Each run as its middle angle in
## degrees.
static func _arcs(on: Array) -> Array:
	var n := on.size()
	var closed: Array = on.duplicate()
	for k in n:
		if not bool(on[k]) and bool(on[(k - 1 + n) % n]) and bool(on[(k + 1) % n]):
			closed[k] = true
	var start := -1
	for k in n:
		if not bool(closed[k]):
			start = k
			break
	if start < 0:
		return [0.0] if n > 0 and bool(closed[0]) else []
	var out: Array = []
	var run: Array = []
	for i in range(1, n + 1):
		var k := (start + i) % n
		if bool(closed[k]):
			run.append(k)
		elif not run.is_empty():
			out.append(float(run[run.size() / 2]) * 360.0 / float(n))
			run = []
	if not run.is_empty():
		out.append(float(run[run.size() / 2]) * 360.0 / float(n))
	return out


static func _deg(on: Array) -> float:
	var n := 0
	for v in on:
		if bool(v):
			n += 1
	return float(n) * 360.0 / float(on.size())


## Everything about one site. `full` adds the entrance arcs (the slow part).
static func measure(space: PhysicsDirectSpaceState3D, nav: RID, map_id: StringName, c: Vector3, r: float, full := true) -> Dictionary:
	var att := yard(map_id, 0)
	var def := yard(map_id, 1)
	var d_att := walk_avg(nav, att, c)
	var d_def := walk_avg(nav, def, c)
	var m := {
		"pos": c, "r": r, "floor": is_floor(space, c), "ring": ring_floor(space, c, r * 0.7),
		"area": plant_area(space, c, r),
		"d_att": d_att, "d_def": d_def, "t_att": d_att / sprint(), "t_def": d_def / sprint(),
		"lead": (d_att - d_def) / sprint(), "spawn_dist": spawn_distance(map_id, c),
	}
	if not full or d_att == INF or d_def == INF:
		return m
	m.merge({"cover": cover(space, c, r), "seen": seen_from_spawns(space, map_id, c, r)})
	m.merge(seen_share(space, map_id, c, r))
	m.merge(sightlines(space, c))
	m.merge(gates(space, nav, c, r, _middle(att), _middle(def), d_att, d_def))
	return m


## The middle four spawns of a yard: enough for the gate routes, a quarter of the path queries.
static func _middle(list: Array) -> Array:
	if list.size() <= 4:
		return list
	var c := Vector3.ZERO
	for p in list:
		c += p
	c /= float(list.size())
	var sorted := list.duplicate()
	sorted.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(c) < b.distance_to(c))
	return sorted.slice(0, 4)


## A and B together: the defenders' rotation and how far the two lie apart.
static func pair(nav: RID, a: Dictionary, b: Dictionary) -> Dictionary:
	var pa: Vector3 = a.pos
	var pb: Vector3 = b.pos
	var rot := walk(nav, pa, pb)
	return {"rotate": rot / sprint(), "apart": pa.distance_to(pb),
		"lead_gap": absf(float(a.lead) - float(b.lead)), "choice_gap": absf(float(a.t_att) - float(b.t_att))}


static func line(name: String, m: Dictionary) -> String:
	var s := "%s %s r%.1f  att %.1f s  def %.1f s  lead %+.1f s  spawn %.0f m  ring %.0f%%  area %.0f m²" % [
		name, str((m.pos as Vector3).snapped(Vector3.ONE * 0.5)), float(m.r), float(m.t_att), float(m.t_def),
		float(m.lead), float(m.spawn_dist), float(m.ring) * 100.0, float(m.area)]
	if m.has("att_arcs"):
		s += "  cover %.2f  long %.0f%% (max %.0f m)  seen %.0f%%%s  in: att %d arcs/%.0f°  def %d/%.0f° (own %d)" % [
			float(m.cover), float(m.long_share) * 100.0, float(m.longest), float(m.seen_share) * 100.0, " (centre)" if bool(m.seen_centre) else "", int(m.att_arcs),
			float(m.att_deg), int(m.def_arcs), float(m.def_deg), int(m.def_own)]
	return s
