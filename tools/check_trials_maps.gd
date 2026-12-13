extends Node
## Trials op elke map (#325/#426): elke lijn in data/trials moet echt te lopen zijn. Geen netwerk, geen bots.
##
## Per map met een Trials-bestand, per lijn:
## 1. elk checkpoint vindt een vloer vlak onder de hint (binnen FLOOR_DY), niet een dak of plafond erboven;
## 2. de vloer ligt boven fall_y (+0,5) en fall_y ligt boven de kill_y van de map, zodat een val je terugzet
##    naar het checkpoint in plaats van je te doden en op een spawn te zetten;
## 3. een pawn past op het checkpoint (geen muur of kist);
## 4. het volgende checkpoint is lopend te halen over de navmesh (de bots' kaart): tricks maken het sneller,
##    maar de lijn mag er niet van afhangen;
## 5. opeenvolgende checkpoints liggen ver genoeg uit elkaar om niet twee tegelijk te pakken.
## De straatniveau-regel (y <= 2) uit check_trials geldt alleen voor Townhouses; de andere maps hebben daken.
const FAIL_LIMIT := 60
const FLOOR_DY := 1.0
const MIN_GAP := 6.0
const Metrics := preload("res://tools/defuse_site_metrics.gd")
const RUN := preload("res://scripts/trials_run.gd")

var failures := 0
var checks := 0
var failures_shown := 0


func _ready() -> void:
	await get_tree().physics_frame
	var maps := 0
	for id in Maps.ORDER:
		if not Trials.has_map(id):
			continue
		maps += 1
		await _test_map(id)
	_ok(maps == Maps.ORDER.size(), "every map has Trials lines (%d of %d)" % [maps, Maps.ORDER.size()])
	print("TRIALS MAPS CHECK: %s (%d failures, %d checks)" % ["OK" if failures == 0 else "FAIL", failures, checks])
	get_tree().quit(0 if failures == 0 else 1)


func _ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  PASS ", what)
		return
	failures += 1
	if failures_shown < FAIL_LIMIT:
		failures_shown += 1
		print("  FAIL ", what)


func _test_map(id: StringName) -> void:
	var info := Maps.info(id)
	var scene := (load(String(info["scene"])) as PackedScene).instantiate() as Node3D
	add_child(scene)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var nav := get_tree().root.get_world_3d().navigation_map
	var baked: bool = await Metrics.bake_nav(get_tree(), scene, id, nav)
	_ok(baked, "%s: the navmesh bakes" % id)
	var kill_y := float(scene.get_meta(&"kill_y", Maps.kill_y(id)))
	var lines := Trials.load_lines(id)
	_ok(lines.size() == Trials.LINE_MAX, "%s has %d lines (got %d)" % [id, Trials.LINE_MAX, lines.size()])
	var ids := {}
	for line in lines:
		var lid := String(line["id"])
		_ok(not ids.has(lid), "%s: line id '%s' is unique" % [id, lid])
		ids[lid] = true
		_ok(String(line["name"]) != "" and String(line.get("hint", "")) != "", "%s/%s has a name and a hint" % [id, lid])
		var fall_y := float(line["fall_y"])
		_ok(fall_y > kill_y, "%s/%s: fall_y %.1f lies above kill_y %.1f" % [id, lid, fall_y, kill_y])
		var raw: Array = line["checkpoints"]
		_ok(raw.size() >= 4, "%s/%s has at least four checkpoints (%d)" % [id, lid, raw.size()])
		var cps: Array[Vector3] = []
		for hint in raw:
			var h := hint as Vector3
			var f := _floor_at(h)
			var tag := "%s/%s cp %d %s" % [id, lid, cps.size(), str(h)]
			_ok(f.y > -INF and absf(f.y - h.y) <= FLOOR_DY, "%s: floor right under the hint (got %s)" % [tag, "none" if f.y == -INF else "%.2f" % f.y])
			if f.y == -INF:
				f = h
			_ok(f.y > fall_y + 0.5, "%s: above fall_y" % tag)
			_ok(_pawn_fits(f), "%s: a pawn fits" % tag)
			cps.append(f)
		for i in range(1, cps.size()):
			var a := cps[i - 1]
			var b := cps[i]
			_ok(Vector2(a.x - b.x, a.z - b.z).length() >= MIN_GAP or absf(a.y - b.y) > Trials.PICK_DY,
				"%s/%s: cp %d and %d are apart" % [id, lid, i - 1, i])
			var w: float = Metrics.walk(nav, a, b)
			_ok(w < INF, "%s/%s: cp %d -> %d is walkable (%s m)" % [id, lid, i - 1, i, "%.0f" % w if w < INF else "no path"])
	scene.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame


## Dezelfde straal als trials_run.gd (_floor_at, vanaf START_Y boven de hint), maar "geen vloer" is -INF.
## Ligt er binnen START_Y een dak boven de hint, dan raakt de game dat dak; FLOOR_DY vangt dat hier.
func _floor_at(p: Vector3) -> Vector3:
	var space := get_tree().root.get_world_3d().direct_space_state
	var hit := _ray(space, Vector3(p.x, p.y + float(RUN.START_Y), p.z), Vector3(p.x, p.y - 4.0, p.z))
	if hit.is_empty():
		return Vector3(p.x, -INF, p.z)
	return Vector3(p.x, float((hit["position"] as Vector3).y) + 0.05, p.z)


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	return space.intersect_ray(q)


func _pawn_fits(at: Vector3) -> bool:
	var sh := CapsuleShape3D.new()
	sh.radius = 0.4
	sh.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(), at + Vector3(0, 1.0, 0))
	q.collide_with_areas = false
	var hits := get_tree().root.get_world_3d().direct_space_state.intersect_shape(q, 8)
	return hits.is_empty()
