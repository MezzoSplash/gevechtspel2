extends Node3D
## #150: writes the surf routes in `data/bot_routes/<map>.json`, next to the generated wallruns.
##
## Like gen_bot_routes, nothing is hand-placed. The generator finds every surf ramp (a patch of faces
## with Player.SURF_MIN..SURF_MAX normals), and for each end of each ramp tries entries a bot can run
## off: walkable floor just past the end, near the ramp's low edge, where the face is at most a jump
## above the floor. Each candidate becomes a route (run-up, edge, onto the ramp, down its length) and
## is then *ridden*: a real bot pawn with its real brain follows it, and only an entry where the bot
## stays on the ramp for RIDE_MIN seconds is kept - the best one per ramp end. So a route in the file is
## one a bot has been seen to surf, not a guess.
##
##   ~/.local/bin/godot --headless --path . res://tools/gen_bot_surf_routes.tscn -- foundry quay
## (no arguments: every map in Maps.ORDER). Re-run after editing a map; the loader drops stale routes.
const SCAN := 60 # m half-size of the scan
const RIDE_MIN := 1.5 # s on the ramp for a route to be kept (check_bot_surf uses the same bar)
const RUN_UP := 5.0
const STEP := 7.0 # m between ramp points
const TICKS := 480
const GOOD_RIDE := 3.5 # s: a side entry this good ends the search for its direction
const SIDE_EVERY := 6.0 # m between side entries tried along a ramp
const JUMP_UP := 1.6 # m: the most a running jump lands on
const OUT_DIR := "res://data/bot_routes/"

var _space: PhysicsDirectSpaceState3D


func _ready() -> void:
	var list: Array[StringName] = []
	for a in OS.get_cmdline_user_args():
		list.append(StringName(a))
	if list.is_empty():
		list = Maps.ORDER.duplicate()
	Game.mode = Game.MODE_FFA
	Game.is_offline = true
	for m in list:
		await _one(m)
	get_tree().quit(0)


func _one(map_id: StringName) -> void:
	Game.map_id = map_id
	var map: Node3D = (load(str(Maps.info(map_id).scene)) as PackedScene).instantiate()
	add_child(map)
	for i in 4:
		await get_tree().physics_frame
	_space = get_world_3d().direct_space_state
	var kept: Array = []
	for ramp in _ramps():
		var from_ends := 0
		for end in [-1, 1]:
			var best := {}
			var best_ride := 0.0
			var cands := _candidates(ramp, end)
			print("SURF %s: ramp %s end %d: %d candidates" % [map_id, ramp.name, end, cands.size()])
			for cand in cands:
				var raw := [{"kind": "surf", "points": cand}]
				if BotRoutes._validate_full(_space, raw, "gen", false)["routes"].is_empty():
					continue
				var ride := await _ride(cand)
				if ride > best_ride:
					best_ride = ride
					best = {"kind": "surf", "points": cand}
			if best_ride >= RIDE_MIN:
				kept.append(best)
				from_ends += 1
				print("SURF %s: ramp %s end %d kept, %.1f s on the ramp" % [map_id, ramp.name, end, best_ride])
			else:
				print("SURF %s: ramp %s end %d: no entry rides (best %.1f s)" % [map_id, ramp.name, end, best_ride])
		if from_ends > 0:
			continue
		# No way on at an end (a narrow deck, an end too high, a ramp at an angle): run along the low
		# edge and jump on from the side, the way a player gets onto Quay's and Skyline's ramps.
		for dir in [-1.0, 1.0]:
			var best := {}
			var best_ride := 0.0
			var cands := _side_candidates(ramp, dir)
			print("SURF %s: ramp %s side %+d: %d candidates" % [map_id, ramp.name, int(dir), cands.size()])
			for cand in cands:
				var raw := [{"kind": "surf", "points": cand}]
				if BotRoutes._validate_full(_space, raw, "gen", false)["routes"].is_empty():
					continue
				var ride := await _ride(cand)
				if ride > best_ride:
					best_ride = ride
					best = {"kind": "surf", "points": cand}
				if best_ride >= GOOD_RIDE:
					break
			if best_ride >= RIDE_MIN:
				kept.append(best)
				print("SURF %s: ramp %s side %+d kept, %.1f s on the ramp" % [map_id, ramp.name, int(dir), best_ride])
			else:
				print("SURF %s: ramp %s side %+d: nothing rides (best %.1f s)" % [map_id, ramp.name, int(dir), best_ride])
	_write(map_id, kept)
	map.queue_free()
	await get_tree().physics_frame


## Surf patches as {name, axis (0 x / 1 z), cells {Vector2i: [y, normal]}, lo, hi (on the long axis)}.
func _ramps() -> Array:
	var cells := {}
	for xi in range(-SCAN, SCAN + 1):
		for zi in range(-SCAN, SCAN + 1):
			var h := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xi, 40, zi), Vector3(xi, -10, zi)))
			if h.is_empty():
				continue
			var n: Vector3 = h.normal
			if n.y > Player.SURF_MIN_NORMAL_Y and n.y < Player.SURF_MAX_NORMAL_Y and float(h.position.y) > 1.0:
				cells[Vector2i(xi, zi)] = [float(h.position.y), n]
	var seen := {}
	var out: Array = []
	for c in cells:
		if seen.has(c):
			continue
		var members := {}
		var stack: Array = [c]
		seen[c] = true
		while not stack.is_empty():
			var q: Vector2i = stack.pop_back()
			members[q] = cells[q]
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nb: Vector2i = q + d
				if cells.has(nb) and not seen.has(nb):
					seen[nb] = true
					stack.append(nb)
		if members.size() < 24:
			continue
		var mn := Vector2i(9999, 9999)
		var mx := Vector2i(-9999, -9999)
		var nsum := Vector3.ZERO
		for m in members:
			mn = Vector2i(mini(mn.x, m.x), mini(mn.y, m.y))
			mx = Vector2i(maxi(mx.x, m.x), maxi(mx.y, m.y))
			nsum += members[m][1]
		var axis := 0 if (mx.x - mn.x) >= (mx.y - mn.y) else 1
		out.append({"name": "%d,%d" % [(mn.x + mx.x) / 2, (mn.y + mx.y) / 2], "axis": axis, "cells": members,
			"lo": mn.x if axis == 0 else mn.y, "hi": mx.x if axis == 0 else mx.y, "n": nsum / members.size()})
	return out


func _pt(axis: int, along: float, lat: float, y: float) -> Vector3:
	return Vector3(along, y, lat) if axis == 0 else Vector3(lat, y, along)


## The ramp's low edge at `along` (lateral coordinate of the lowest cell in that slice), or NAN.
func _low_edge(ramp: Dictionary, along: int) -> Array:
	var best := []
	for c in ramp["cells"]:
		var a: int = c.x if ramp["axis"] == 0 else c.y
		if a != along:
			continue
		var y: float = ramp["cells"][c][0]
		if best.is_empty() or y < float(best[1]):
			best = [c.y if ramp["axis"] == 0 else c.x, y]
	return best


## First solid face straight down from `from_y` at (x, z).
func _down(x: float, z: float, from_y: float) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -10.0, z)))


## Entries at one end: floor just past the end near the low edge, then onto the ramp and down it.
func _candidates(ramp: Dictionary, end: int) -> Array:
	var out: Array = []
	var axis: int = ramp["axis"]
	var edge_at: int = ramp["hi"] if end > 0 else ramp["lo"]
	var inward := -float(end) # along the axis, into the ramp
	var low := _low_edge(ramp, edge_at - end) # a slice inside the end
	if low.is_empty():
		return out
	var n: Vector3 = ramp["n"]
	var to_high := -signf(n.x if axis == 1 else n.z) # lateral direction up the face
	for lat_off in [0.0, 0.5, 1.0]:
		var lat: float = float(low[0]) + to_high * float(lat_off)
		for out_d: float in [0.8, 1.8, 3.0]:
			var p1_xz := _pt(axis, edge_at + end * out_d, lat, 0.0)
			var top := float(low[1]) + 4.0 # just above the ramp's low edge here: no roof above it counts
			var f1 := _down(p1_xz.x, p1_xz.z, top)
			if f1.is_empty() or (f1.normal as Vector3).y < BotRoutes.WALKABLE_NY:
				continue
			var y1 := float(f1.position.y)
			var fp := _pt(axis, edge_at - end * 1.0, lat, 0.0)
			var face := _down(fp.x, fp.z, top + 2.0)
			if face.is_empty():
				continue
			var rise := float(face.position.y) - y1
			if rise < -0.5 or rise > 1.6:
				continue
			var p0 := _pt(axis, edge_at + end * (out_d + RUN_UP), lat, 0.0)
			var f0 := _down(p0.x, p0.z, top)
			if f0.is_empty() or absf(float(f0.position.y) - y1) > 0.6:
				continue
			var pts: Array = [[p0.x, float(f0.position.y), p0.z], [p1_xz.x, y1, p1_xz.z]]
			var ride_lat := float(low[0]) + to_high * 1.2
			var along := float(edge_at) + inward * 3.0
			var last := float(ramp["lo"] if end > 0 else ramp["hi"]) - inward * 2.0
			while (along - last) * inward < 0.0:
				var rp := _pt(axis, along, ride_lat, 0.0)
				var s := _down(rp.x, rp.z, 40.0)
				if s.is_empty() or (s.normal as Vector3).y >= Player.SURF_MAX_NORMAL_Y:
					break
				if s.is_empty():
					break
				pts.append([snappedf(_pt(axis, along, ride_lat, 0).x, 0.1), snappedf(float(s.position.y) + 0.1, 0.1), snappedf(_pt(axis, along, ride_lat, 0).z, 0.1)])
				along += inward * STEP
			if pts.size() >= 4:
				out.append(pts)
	return out


## The ramp's own frame: `u` runs along it, `v` up its face (away from the low edge), both level.
## Works for a ramp at any angle (Quay's middle ramps run diagonally).
func _frame(ramp: Dictionary) -> Array:
	var n: Vector3 = ramp["n"]
	var v := Vector3(-n.x, 0.0, -n.z).normalized()
	var u := Vector3(-v.z, 0.0, v.x)
	return [u, v]


## Per 1 m slice along the ramp: the lowest lateral coordinate of the face (its low edge) and its height.
func _low_edges(ramp: Dictionary) -> Dictionary:
	var f := _frame(ramp)
	var u: Vector3 = f[0]
	var v: Vector3 = f[1]
	var out := {}
	for c in ramp["cells"]:
		var p := Vector3(c.x, 0.0, c.y)
		var a := roundi(p.dot(u))
		var l := p.dot(v)
		if not out.has(a) or l < float(out[a][0]):
			out[a] = [l, float(ramp["cells"][c][0])]
	return out


## Per 1 m slice: the highest lateral coordinate of the face (its top edge) and its height.
func _high_edges(ramp: Dictionary) -> Dictionary:
	var f := _frame(ramp)
	var u: Vector3 = f[0]
	var v: Vector3 = f[1]
	var out := {}
	for c in ramp["cells"]:
		var p := Vector3(c.x, 0.0, c.y)
		var a := roundi(p.dot(u))
		var l := p.dot(v)
		if not out.has(a) or l > float(out[a][0]):
			out[a] = [l, float(ramp["cells"][c][0])]
	return out


func _at(u: Vector3, v: Vector3, along: float, lat: float) -> Vector3:
	return u * along + v * lat


## Side entries for travel `dir` along the ramp: floor just off the low edge, a run-up along the ramp,
## a jump onto the face where it is at most JUMP_UP above that floor, then down the ramp's length.
func _side_candidates(ramp: Dictionary, dir: float) -> Array:
	var out: Array = []
	var f := _frame(ramp)
	var u: Vector3 = f[0]
	var v: Vector3 = f[1]
	var edges := _low_edges(ramp)
	if edges.size() < 8:
		return out
	var keys := edges.keys()
	keys.sort()
	var amin: int = keys[0]
	var amax: int = keys[keys.size() - 1]
	var s := float(amin) + 3.0
	while s <= float(amax) - 3.0:
		var a := roundi(s)
		if edges.has(a):
			var lmin: float = edges[a][0]
			for off in [0.8, 1.6]:
				var p1 := _at(u, v, s, lmin - off)
				var fl := _down(p1.x, p1.z, float(edges[a][1]) + 3.0)
				if fl.is_empty() or (fl.normal as Vector3).y < BotRoutes.WALKABLE_NY:
					continue
				var y1 := float(fl.position.y)
				var a2 := roundi(s + dir * 2.0)
				if not edges.has(a2):
					continue
				var fp := _at(u, v, s + dir * 2.0, float(edges[a2][0]) + 0.6)
				var face := _down(fp.x, fp.z, y1 + JUMP_UP + 3.0)
				if face.is_empty():
					continue
				var rise := float(face.position.y) - y1
				if rise < 0.2 or rise > JUMP_UP:
					continue
				var p0 := p1 - u * dir * RUN_UP
				var f0 := _down(p0.x, p0.z, y1 + 2.0)
				if f0.is_empty() or absf(float(f0.position.y) - y1) > 0.6 or (f0.normal as Vector3).y < BotRoutes.WALKABLE_NY:
					continue
				var pts: Array = [[p0.x, float(f0.position.y), p0.z], [p1.x, y1, p1.z]]
				var along := s + dir * 3.0
				while true:
					var ak := roundi(along)
					if not edges.has(ak):
						break
					var rp := _at(u, v, along, float(edges[ak][0]) + 1.2)
					var sf := _down(rp.x, rp.z, 40.0)
					if sf.is_empty() or (sf.normal as Vector3).y >= Player.SURF_MAX_NORMAL_Y:
						break
					pts.append([snappedf(rp.x, 0.1), snappedf(float(sf.position.y) + 0.1, 0.1), snappedf(rp.z, 0.1)])
					along += dir * STEP
				if pts.size() >= 4:
					out.append(pts)
			# From the top: a deck along the high edge, then step down onto the face (Quay's flank rides
			# start high on the face with speed, which only a drop from up there gives).
			var highs := _high_edges(ramp)
			if highs.has(a):
				var lmax: float = highs[a][0]
				var yh: float = highs[a][1]
				for off in [0.8, 1.6]:
					var t1 := _at(u, v, s, lmax + off)
					var ft := _down(t1.x, t1.z, yh + 3.0)
					if ft.is_empty() or (ft.normal as Vector3).y < BotRoutes.WALKABLE_NY:
						continue
					var yt := float(ft.position.y)
					if yt < yh - 1.0 or yt > yh + 2.5:
						continue
					var t0 := t1 - u * dir * RUN_UP
					var f0t := _down(t0.x, t0.z, yt + 2.0)
					if f0t.is_empty() or absf(float(f0t.position.y) - yt) > 0.6 or (f0t.normal as Vector3).y < BotRoutes.WALKABLE_NY:
						continue
					var tp: Array = [[t0.x, float(f0t.position.y), t0.z], [t1.x, yt, t1.z]]
					var along2 := s + dir * 3.0
					var first := true
					while true:
						var ak := roundi(along2)
						if not highs.has(ak) or not edges.has(ak):
							break
						# The first point a little way down the face, then the ride line nearer the middle.
						var lat := float(highs[ak][0]) - (1.5 if first else 2.5)
						lat = maxf(lat, float(edges[ak][0]) + 1.0)
						var rp := _at(u, v, along2, lat)
						var sf := _down(rp.x, rp.z, 40.0)
						if sf.is_empty() or (sf.normal as Vector3).y >= Player.SURF_MAX_NORMAL_Y:
							break
						tp.append([snappedf(rp.x, 0.1), snappedf(float(sf.position.y) + 0.1, 0.1), snappedf(rp.z, 0.1)])
						along2 += dir * STEP
						first = false
					if tp.size() >= 4:
						out.append(tp)
		s += SIDE_EVERY
	return out


func _pawn(at: Vector3) -> Player:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = -1
	p.is_bot = true
	p.position = at
	p.set_physics_process(false)
	p.set_process(false)
	add_child(p)
	p.grenades = 0
	p._bot_brain = null
	return p


## Rides a candidate the way check_bot_surf does; returns seconds on a ramp.
func _ride(pts: Array) -> float:
	var start := Vector3(pts[0][0], pts[0][1], pts[0][2])
	var end := Vector3(pts[pts.size() - 1][0], pts[pts.size() - 1][1], pts[pts.size() - 1][2])
	var bot := _pawn(start + Vector3(0, 0.3, 0))
	var enemy := _pawn(end + (end - start).normalized() * 30.0 + Vector3(0, 0.5, 0))
	var brain := BotBrain.new()
	brain.setup(bot, null)
	for i in 4:
		await get_tree().physics_frame
	bot.global_position = start + Vector3(0, 0.3, 0)
	bot.velocity = Vector3.ZERO
	var pv: Array[Vector3] = []
	for p in pts:
		pv.append(Vector3(p[0], p[1], p[2]))
	brain._target = enemy
	brain._hint = {"kind": &"surf", "points": pv}
	brain._hint_i = 1
	brain._hint_pos = bot.global_position
	brain._hint_t = 0.0
	var dt := 1.0 / 60.0
	var ride := 0.0
	for f in TICKS:
		if not bot.is_on_floor():
			bot.velocity.y += float(bot.get_gravity().y) * dt
		else:
			bot.velocity.y = 0.0
		if brain._hint.is_empty():
			if not bot.is_surfing():
				break
			BotSurf.steer(brain, dt)
		else:
			BotHunt.follow_hint(brain, enemy, dt)
		brain._move(dt)
		await get_tree().physics_frame
		if bot.is_surfing():
			ride += dt
		if bot.global_position.y < -20.0:
			break
	bot.queue_free()
	enemy.queue_free()
	await get_tree().physics_frame
	return ride


func _write(map_id: StringName, kept: Array) -> void:
	var path := OUT_DIR + str(map_id) + ".json"
	var routes: Array = []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		for r in (parsed as Dictionary).get("routes", []):
			if str((r as Dictionary).get("kind", "")) != "surf":
				routes.append(r)
	for r in kept:
		var pts: Array = []
		for p in r["points"]:
			pts.append([snappedf(float(p[0]), 0.1), snappedf(float(p[1]), 0.1), snappedf(float(p[2]), 0.1)])
		routes.append({"kind": "surf", "points": pts})
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"routes": routes}, "  "))
	f.close()
	print("SURF %s: %d surf routes written" % [map_id, kept.size()])
