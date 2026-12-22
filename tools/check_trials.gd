extends Node
## Trials-check (#325): de data, de loop en de opslag. Geen netwerk, geen bots.
##
## Wat het bewijst:
## 1. elke lijn heeft minstens twee checkpoints en elk checkpoint heeft een vloer onder zich;
## 2. in volgorde lopen geeft een tijd, de laatste checkpoint sluit de run af;
## 3. een checkpoint overslaan kan niet: alleen de volgende telt;
## 4. een snellere tijd wint, een langzame overschrijft de beste niet, en de ghost hoort bij de tijd;
## 5. de ghost heeft de lengte van de run en de HUD leest dezelfde waarden.
const FAIL_LIMIT := 40

var failures := 0
var checks := 0
var failures_shown := 0


func _ready() -> void:
	await get_tree().physics_frame
	Trials.clear_all()
	_test_data()
	_test_maps()
	_test_daily()
	await _test_run()
	_test_store()
	_test_format()
	_test_keys()
	print("TRIALS CHECK: %s (%d failures, %d checks)" % ["OK" if failures == 0 else "FAIL", failures, checks])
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


func _test_data() -> void:
	var lines := Trials.load_lines(&"townhouses")
	_ok(lines.size() == 3, "townhouses has three lines (got %d)" % lines.size())
	var ids := []
	for line in lines:
		ids.append(line["id"])
		_ok((line["checkpoints"] as Array).size() >= 2, "line '%s' has at least two checkpoints (%d)" % [line["id"], (line["checkpoints"] as Array).size()])
		_ok(String(line["name"]) != "", "line '%s' has a name" % line["id"])
	_ok(ids == ["kade", "brug", "ommeland"], "the three lines are kade, brug and ommeland (got %s)" % str(ids))
	_ok(Trials.load_lines(&"foundry") == [] or Trials.load_lines(&"foundry").size() >= 1, "another map either has lines or returns an empty list, not a crash")
	_ok(not Trials.has_map(&"nope"), "a map without a file has no lines")


## #426: elke map heeft lijnen; Trials start op de gekozen map en wisselt in menuvolgorde.
func _test_maps() -> void:
	_ok(Trials.maps() == Maps.ORDER, "every map in the menu has Trials lines (got %s)" % str(Trials.maps()))
	_ok(not Trials.maps().has(&"tutorial"), "the tutorial line is not a Trials map")
	_ok(Trials.course_map(&"quay") == &"quay", "Trials starts on the chosen map")
	_ok(Trials.course_map(&"nope") == &"townhouses" and Trials.course_map(&"") == &"townhouses", "an unknown map falls back to Townhouses")
	_ok(Trials.next_map(&"townhouses") == &"foundry" and Trials.next_map(&"skyline") == &"townhouses", "the next map follows the menu order and wraps")


## #426: de dagelijkse uitdaging. Alleen de datum bepaalt de lijn; elke lijn komt aan de beurt, twee dagen
## achter elkaar nooit dezelfde map, en de dagtijd staat los van het lijnrecord.
func _test_daily() -> void:
	var a := Trials.daily_pick("2026-12-13")
	_ok(not a.is_empty() and a == Trials.daily_pick("2026-12-13"), "the same date gives the same line (%s)" % str(a))
	_ok(Trials.day_number("2026-12-14") - Trials.day_number("2026-12-13") == 1, "day numbers count days")
	var total := 0
	for id in Trials.maps():
		total += Trials.load_lines(id).size()
	var seen := {}
	var same_map_twice := 0
	var prev := {}
	for d in total:
		var date := Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string("2026-12-13T00:00:00") + d * 86400)
		var p := Trials.daily_pick(date)
		seen["%s/%d" % [p["map"], p["line"]]] = true
		if not prev.is_empty() and prev["map"] == p["map"]:
			same_map_twice += 1
		prev = p
	_ok(seen.size() == total, "in %d days every line is the daily once (%d different)" % [total, seen.size()])
	_ok(same_map_twice == 0, "two days in a row never share a map (%d times)" % same_map_twice)
	Trials.clear_all()
	_ok(Trials.daily_best("2026-12-13") == 0, "no daily time yet")
	_ok(Trials.save_daily("2026-12-13", 30000) and not Trials.save_daily("2026-12-13", 31000), "a slower daily time is not the day's best")
	_ok(Trials.save_daily("2026-12-13", 29000) and Trials.daily_best("2026-12-13") == 29000, "a faster one is")
	_ok(Trials.daily_best("2026-12-14") == 0 and Trials.best_ms(StringName(a["map"]), int(a["line"])) == 0,
		"the day's best is its own: not another day's, not the line record")
	Trials.clear_all()


## Bouwt de map en een pawn, en loopt de checkpoints in volgorde af.
func _test_run() -> void:
	var scene := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(scene)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = 1
	p.set_physics_process(false) # de check zet de positie zelf
	add_child(p)
	await get_tree().physics_frame

	var run := Node3D.new()
	run.set_script(load("res://scripts/trials_run.gd"))
	add_child(run)
	var ok: bool = run.setup(scene, p, &"townhouses", 0)
	_ok(ok, "the first line loads")
	_ok((run.checkpoints as Array).size() == 7, "the kade line has seven checkpoints (got %d)" % (run.checkpoints as Array).size())

	# Elk checkpoint heeft een vloer: de hint-Y (0) is vervangen door de hoogte van de hit.
	var with_floor := 0
	for cp in run.checkpoints:
		if absf((cp as Vector3).y) < 6.0:
			with_floor += 1
	_ok(with_floor == (run.checkpoints as Array).size(), "every checkpoint found a floor (%d of %d)" % [with_floor, (run.checkpoints as Array).size()])
	# Playtest: the Brug line lay on the canal floor and the Ommeland finish on a roof. Every checkpoint of
	# every line must stand above the water, on open ground (a pawn fits), at walking height.
	for li in run.lines.size():
		run.line_index = li
		run._load_line()
		var bad: Array = []
		for cp in run.checkpoints:
			if (cp as Vector3).y <= run.fall_y + 0.5 or (cp as Vector3).y > 2.0 or not _pawn_fits(cp as Vector3):
				bad.append(cp)
		_ok(bad.is_empty(), "line '%s': every checkpoint above the water, at street level, open (bad: %s)" % [run.lines[li]["id"], str(bad)])
	run.line_index = 0
	run._load_line()
	var to_next: Vector3 = (run.checkpoints[1] as Vector3) - (run.checkpoints[0] as Vector3)
	var look := -p.global_transform.basis.z
	_ok(Vector2(look.x, look.z).normalized().dot(Vector2(to_next.x, to_next.z).normalized()) > 0.99, "the start faces the first checkpoint")

	# Overslaan kan niet: zet de pawn meteen op het laatste checkpoint.
	p.global_position = run.checkpoints[run.checkpoints.size() - 1]
	for i in 5:
		await get_tree().physics_frame
	_ok(not run.finished_run, "standing on the last checkpoint does not finish the run on its own")
	_ok(run.next_cp == 1, "the run still expects the first checkpoint (next %d)" % run.next_cp)

	# In volgorde afleggen: eerst weg van de start (klok start), dan elk checkpoint aanraken.
	p.global_position = run.checkpoints[0] + Vector3(0, 0, -3)
	for i in 3:
		await get_tree().physics_frame
	_ok(run.running, "leaving the start starts the clock")
	# Under a checkpoint does not count (the height matters, not only the flat distance).
	p.global_position = run.checkpoints[1] + Vector3(0, -4.0, 0)
	for j in 3:
		await get_tree().physics_frame
	_ok(run.next_cp == 1, "passing 4 m under a checkpoint does not count it")
	# The clock: 60 physics ticks are one second, not 60 x round(16.7 ms) = 1.02 s.
	var t0: int = run.run_ms
	for j in 60:
		await get_tree().physics_frame
	_ok(absi(int(run.run_ms) - t0 - 1000) <= 20, "60 ticks add one second to the clock (%d ms)" % (int(run.run_ms) - t0))
	var visited := 0
	for i in range(1, (run.checkpoints as Array).size()):
		p.global_position = run.checkpoints[i]
		for j in 3:
			await get_tree().physics_frame
		visited += 1
	_ok(run.finished_run, "touching the last checkpoint in order finishes the run")
	_ok(run.run_ms > 0, "the run has a time (%d ms)" % run.run_ms)
	_ok(run.next_cp == (run.checkpoints as Array).size(), "all checkpoints were counted (%d of %d)" % [run.next_cp, (run.checkpoints as Array).size()])
	_ok(visited == (run.checkpoints as Array).size() - 1, "every checkpoint was walked, none skipped")

	# De ghost hoort bij de run: ~30 samples per seconde.
	var ghost := Trials.load_ghost(&"townhouses", 0)
	_ok(ghost.size() > 0, "the run saved a ghost (%d floats)" % ghost.size())
	var samples := ghost.size() / 4
	var expected := maxi(1, int(round(run.run_ms / 1000.0 * 30.0)))
	_ok(absi(samples - expected) <= 3, "the ghost has about one sample per 33 ms (%d, expected ~%d)" % [samples, expected])
	_ok(Trials.best_ms(&"townhouses", 0) == run.run_ms, "the fastest time is the one in the save file")
	var bs := Trials.best_splits(&"townhouses", 0)
	_ok(bs.size() == (run.checkpoints as Array).size() - 1 and bs[bs.size() - 1] == run.run_ms, "the best run's splits are saved, the last one is the finish (%s)" % str(bs))

	# Opnieuw starten zet de klok en de checkpoints terug.
	run.restart()
	_ok(not run.running and not run.finished_run and run.next_cp == 1, "restart clears the clock and the checkpoints")
	_ok(p.global_position.distance_to(run.checkpoints[0]) < 0.6, "restart puts the pawn back at the start")
	# A second run: at the first checkpoint the HUD gets the split against the best run.
	p.global_position = run.checkpoints[0] + Vector3(0, 0, -3)
	for j in 3:
		await get_tree().physics_frame
	p.global_position = run.checkpoints[1]
	for j in 3:
		await get_tree().physics_frame
	var dv: String = run.delta_vs_best()
	_ok(dv != "" and (dv.begins_with("-") or dv.begins_with("+") or dv.begins_with("±")), "a split against the best run shows at a checkpoint (%s)" % dv)
	run.restart()

	# Een andere lijn heeft eigen checkpoints en een eigen beste tijd.
	run.next_line()
	_ok(run.line_index == 1, "next line switches to the next line")
	_ok((run.checkpoints as Array).size() == 7, "the brug line zigzags over the three bridges: seven checkpoints (got %d)" % (run.checkpoints as Array).size())
	_ok(run.best == 0, "the brug line has no time yet")

	# #426: een dagrun is alleen de lijn van die dag; met "volgende lijn" ben je er weer uit.
	var day := ""
	for d in 40:
		var date := Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string("2026-12-13T00:00:00") + d * 86400)
		var dp := Trials.daily_pick(date)
		if dp["map"] == &"townhouses" and int(dp["line"]) == run.line_index:
			day = date
			break
	_ok(day != "", "some day has this Townhouses line as the daily")
	run.daily = day
	_ok(run.is_daily(), "on the day's line the run is the daily")
	run.daily = ""
	_ok(not run.is_daily(), "a run without a date is not the daily")

	# #426: in Trials loopt "volgende lijn" na de laatste lijn door naar de volgende map; Main laadt die.
	run.next_line()
	_ok(run.line_index == 2, "next line again reaches the last line")
	var asked: Array = []
	var on_map := func(id: StringName) -> void: asked.append(id)
	run.map_requested.connect(on_map)
	run.multi_map = true
	run.next_line()
	_ok(asked == [&"foundry"] and run.line_index == 2, "past the last line Trials asks for the next map (got %s)" % str(asked))
	run.multi_map = false
	run.next_line()
	_ok(run.line_index == 0 and asked.size() == 1, "without multi_map (tutorial, checks) the lines wrap on the same map")
	run.map_requested.disconnect(on_map)

	await _hud(run)
	run.queue_free()
	scene.queue_free()
	p.queue_free()
	await get_tree().process_frame


## #596: the keys only while the clock stands still, and nothing about a time you do not have.
func _hud(run: Node) -> void:
	var hud := CanvasLayer.new()
	hud.set_script(load("res://scripts/hud/trials_hud.gd"))
	add_child(hud)
	run.restart()
	run.best = 0
	hud.refresh(run)
	_ok(not hud._best.visible, "HUD: no line about a missing time (%s)" % hud._best.text)
	_ok(hud._hint.visible and hud._hint.text.contains(Game.prompt_key("trials_restart") + " ") and hud._hint.text.contains(Game.prompt_key("trials_next_line")), "HUD: the keys before a run (%s)" % hud._hint.text)
	var kb: String = hud._hint.text
	PadInput.active = true
	hud.refresh(run)
	_ok(hud._hint.text != kb and hud._hint.text.contains(Game.prompt_key("trials_restart")), "HUD: a controller gets its own buttons (%s)" % hud._hint.text)
	PadInput.active = false
	run.running = true
	run.best = 42000
	hud.refresh(run)
	_ok(not hud._hint.visible, "HUD: no keys while the clock runs")
	_ok(hud._best.visible and hud._best.text.contains(Trials.format_ms(42000)), "HUD: the time to beat (%s)" % hud._best.text)
	run.running = false
	run.finished_run = true
	hud.refresh(run)
	_ok(hud._hint.visible, "HUD: the keys are back after the finish")
	run.restart()
	var online: Node = load("res://scripts/trials_online.gd").new()
	online.state = "ok"
	_ok(online.summary() == "", "HUD: no line about a world list without times (%s)" % online.summary())
	online.line_board = {"top": [{"ms": 39800, "n": "Zed"}]}
	_ok(online.summary().contains(Trials.format_ms(39800)) and not online.summary().contains("\n"), "HUD: the world record on one line (%s)" % online.summary())
	online.free()
	hud.queue_free()
	await get_tree().process_frame


func _test_store() -> void:
	Trials.clear_all()
	_ok(Trials.best_ms(&"townhouses", 2) == 0, "an empty save has no time")
	_ok(Trials.save_best(&"townhouses", 2, 42000, PackedFloat32Array([1, 2, 3, 4])), "the first time is a record")
	_ok(Trials.best_ms(&"townhouses", 2) == 42000, "and it is stored")
	_ok(not Trials.save_best(&"townhouses", 2, 51000), "a slower time is not a record")
	_ok(Trials.best_ms(&"townhouses", 2) == 42000, "and does not overwrite the record")
	_ok(Trials.save_best(&"townhouses", 2, 39000), "a faster time is a record")
	_ok(Trials.best_ms(&"townhouses", 2) == 39000, "and replaces the old one")
	_ok(Trials.best_ms(&"townhouses", 1) == 0, "another line keeps its own time")
	var ghost := Trials.load_ghost(&"townhouses", 2)
	_ok(ghost.size() == 4 and ghost[0] == 1.0, "the ghost round-trips through the file")
	Trials.clear_all()
	_ok(Trials.best_ms(&"townhouses", 2) == 0, "clear_all wipes the times")


func _test_format() -> void:
	_ok(Trials.format_ms(0) == "0.00s", "0 ms formats as 0.00s (got %s)" % Trials.format_ms(0))
	_ok(Trials.format_ms(12340) == "12.34s", "12340 ms formats as 12.34s (got %s)" % Trials.format_ms(12340))
	_ok(Trials.format_ms(65120) == "1:05.12", "65120 ms formats as 1:05.12 (got %s)" % Trials.format_ms(65120))
	_ok(Trials.format_ms(-1) == "--:--", "a missing time formats as --:--")


## Playtest: "next line" was a hard-coded T, the chat key. Both Trials keys are actions now, rebindable,
## and no Trials action may share a default key with chat or another gameplay action.
func _test_keys() -> void:
	var next_ev := InputEventKey.new()
	next_ev.physical_keycode = KEY_N
	var chat_ev := InputEventKey.new()
	chat_ev.physical_keycode = KEY_T
	_ok(InputMap.has_action("trials_next_line") and InputMap.action_has_event("trials_next_line", next_ev), "next line is N by default")
	_ok(not InputMap.action_has_event("trials_next_line", chat_ev), "next line is not on the chat key")
	var listed: Array = []
	for row in Game.REBIND_ACTIONS:
		listed.append(str(row[0]))
	_ok(listed.has("trials_restart") and listed.has("trials_next_line"), "both Trials keys are in Settings > Controls")


func _pawn_fits(at: Vector3) -> bool:
	var sh := CapsuleShape3D.new()
	sh.radius = 0.4
	sh.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(), at + Vector3(0, 1.0, 0))
	q.collide_with_areas = false
	var hits := get_tree().root.get_world_3d().direct_space_state.intersect_shape(q, 8)
	for h in hits:
		if h.collider is Player:
			continue
		return false
	return true
