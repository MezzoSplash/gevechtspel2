extends Node
## #325 headless: de style-trial. Opslag (hoger is beter), plekken per map, en een run via Main op Quay:
## vier stilstaande doelen zonder brein, geen combo vóór de klok, een combo landen op een doel telt met
## de matchregels, een geraakt doel komt op een andere plek terug, vallen zet je terug en kost de combo,
## bij nul telt een open combo niet, het record wordt opgeslagen, #553: herladen (R) of een tik herstart niet,
## style_restart vasthouden wel, het eindscherm zegt wat er gebeurd is, de HUD ligt niet over de minimap, en het menu ruimt
## alles op (ook Game._round_active, zodat een gewone Trials-run daarna geen combo's bouwt).
##   godot --headless res://tools/check_style_trial.tscn   → "STYLE TRIAL CHECK: OK"
## De echte trials.cfg van deze machine wordt vooraf bewaard en achteraf teruggezet.

var fails := 0
var checks := 0
var _saved_cfg := PackedByteArray()
var _had_cfg := false


func _ok(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("  FAIL ", msg)


func _ready() -> void:
	_had_cfg = FileAccess.file_exists(Trials.SAVE_PATH)
	if _had_cfg:
		_saved_cfg = FileAccess.get_file_as_bytes(Trials.SAVE_PATH)
	_test_store()
	_test_spots()
	await get_tree().process_frame
	await _test_run()
	_restore()
	print("STYLE TRIAL CHECK: %s (%d checks, %d failures)" % ["OK" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


## Een echte toetsdruk en -loslating, met een paar physics-frames ertussen.
func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		for i in 3:
			await get_tree().physics_frame


func _restore() -> void:
	if _had_cfg:
		var f := FileAccess.open(Trials.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved_cfg)
		f.close()
	elif FileAccess.file_exists(Trials.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Trials.SAVE_PATH))


func _test_store() -> void:
	var cfg := ConfigFile.new()
	cfg.save(Trials.SAVE_PATH)
	_ok(Trials.style_best(&"quay") == 0, "leeg: geen record")
	_ok(not Trials.save_style(&"quay", 0), "0 punten is geen record")
	_ok(Trials.save_style(&"quay", 500), "eerste score is een record")
	_ok(not Trials.save_style(&"quay", 400), "lager is geen record")
	_ok(not Trials.save_style(&"quay", 500), "gelijk is geen record")
	_ok(Trials.save_style(&"quay", 900) and Trials.style_best(&"quay") == 900, "hoger wel")
	_ok(Trials.style_best(&"foundry") == 0, "records per map")
	_ok(Trials.best_ms(&"quay", 0) == 0, "los van de lijnrecords")
	for pair in [[0, "0"], [999, "999"], [1240, "1 240"], [1234567, "1 234 567"], [-1500, "-1 500"]]:
		_ok(Trials.format_points(int(pair[0])) == String(pair[1]),
			"format_points(%d) = %s (nu %s)" % [pair[0], pair[1], Trials.format_points(int(pair[0]))])
	cfg.save(Trials.SAVE_PATH)


func _test_spots() -> void:
	for map_id in Trials.maps():
		var spots := Trials.style_spots(map_id)
		var start := Trials.style_start(map_id)
		_ok(spots.size() >= Trials.STYLE_TARGETS + 2, "%s: genoeg plekken (%d)" % [map_id, spots.size()])
		for i in spots.size():
			_ok(spots[i].distance_to(start) >= Trials.STYLE_TARGET_GAP, "%s: plek %d niet bij de start" % [map_id, i])
			for j in range(i + 1, spots.size()):
				_ok(spots[i].distance_to(spots[j]) >= Trials.STYLE_SPOT_MERGE, "%s: plekken %d en %d apart" % [map_id, i, j])


func _on_spot(run: Node, p: Vector3) -> bool:
	for s in run.spots:
		if Vector2(s.x - p.x, s.z - p.z).length() < 0.6:
			return true
	return false


func _test_run() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.0).timeout
	var results: Array = []
	main._play_style(&"quay")
	var run: Node = null
	for i in 100:
		await get_tree().physics_frame
		if main.trials != null and main.trials.get_script() == load("res://scripts/style_trial.gd"):
			run = main.trials
			break
	_ok(run != null, "de style-trial start via Main")
	if run == null:
		return
	run.finished.connect(func(pts: int, rec: bool) -> void: results.append([pts, rec]))
	var me: Player = Game.player_for_peer(main.multiplayer.get_unique_id())
	var my_id := me.peer_id
	_ok(Game.trials and Game.map_id == &"quay", "Trials-sessie op Quay")
	_ok(run.targets.size() == Trials.STYLE_TARGETS, "%d doelen (nu %d)" % [Trials.STYLE_TARGETS, run.targets.size()])
	for t in run.targets:
		_ok(t.is_bot and t._bot_brain == null and t.team_id == Game.TEAM_B and not t.is_dead, "%s: een doel zonder brein, tegenstander" % t.display_name)
		_ok(_on_spot(run, t.global_position), "%s staat op een plek" % t.display_name)
		_ok(t.global_position.distance_to(me.global_position) >= Trials.STYLE_TARGET_GAP, "%s niet bij de speler" % t.display_name)
	var hud = main.get_node("CanvasLayer/Hud")
	await get_tree().process_frame
	_ok(not hud.timer_label.visible, "geen matchklok in beeld")
	_ok(main.trials_hud != null and main.trials_hud.name == "StyleTrialHud", "de style-HUD hangt erbij")

	# Vóór de klok: niets telt.
	_ok(not run.running and not Game._round_active, "klok staat stil, ronde niet live")
	Game.combo_move(my_id, Combo.WALLRUN)
	_ok(Game.combo_of(my_id).is_empty(), "geen combo vóór de start")

	# Stilstaan: een doel beweegt niet.
	var t0: Player = run.targets[0]
	var p0 := t0.global_position
	await get_tree().create_timer(0.5).timeout
	_ok(t0.global_position.distance_to(p0) < 0.01, "een doel staat stil")

	# Start: weglopen.
	me.global_position = run._start + Vector3(3.0, 0.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_ok(run.running and Game._round_active, "weglopen start de klok")
	_ok(run.time_left < Trials.STYLE_TIME, "de klok loopt af")

	# Een combo landen op een doel: WALLRUN 60 + WALL JUMP 80 = 140, ×1.5 = 210 (TDM: geen killstreak-factor).
	Game.streak_progress.erase(my_id)
	Game.kill_progress.erase(my_id)
	Game.combo_move(my_id, Combo.WALLRUN)
	Game.combo_move(my_id, Combo.WALLJUMP)
	_ok(int(Game.combo_of(my_id).get("pts", 0)) == 140, "combo bouwt op terwijl de klok loopt")
	var hit_pos := t0.global_position
	t0.apply_hit(t0.global_position + Vector3.UP, Vector3.UP, 999.0, false, my_id, &"rifle") # de echte weg: schade, dood, kill
	await get_tree().physics_frame
	_ok(int(run.points) == 210, "combo geland op een doel: 210 (nu %d)" % int(run.points))
	_ok(t0.is_dead, "het doel is geraakt")
	await get_tree().create_timer(Player.RESPAWN_TIME + 0.4).timeout
	_ok(not t0.is_dead, "het doel komt terug")
	_ok(t0.global_position.distance_to(hit_pos) > 1.0 and _on_spot(run, t0.global_position),
		"... op een andere plek (%s -> %s)" % [hit_pos, t0.global_position])
	_ok(t0._bot_brain == null, "... nog steeds zonder brein")

	# #553: herladen (R, de echte toets) tijdens een run herstart niets; een tik op style_restart ook niet.
	var before_left: float = run.time_left
	await _key(KEY_R)
	_ok(run.running and int(run.points) == 210 and float(run.time_left) < before_left, "R (herladen) laat de run lopen (punten %d)" % int(run.points))
	Input.action_press("style_restart")
	for i in 12: # 0,2 s
		await get_tree().physics_frame
	_ok(float(run.restart_hold) > 0.0, "vasthouden telt op (%.2f)" % float(run.restart_hold))
	Input.action_release("style_restart")
	await get_tree().physics_frame
	_ok(run.running and int(run.points) == 210 and float(run.restart_hold) == 0.0, "een korte tik op style_restart herstart niet")
	# Backspace in de chat is wissen, geen herstart.
	Game.chat_open = true
	Input.action_press("style_restart")
	for i in 50:
		await get_tree().physics_frame
	Input.action_release("style_restart")
	Game.chat_open = false
	_ok(run.running and int(run.points) == 210, "style_restart vasthouden met de chat open herstart niet")
	# De HUD: midden-boven, niet over de minimap, en zonder killstreak-kolom.
	await get_tree().process_frame
	var panel := main.trials_hud.get_node("StylePanel") as Control
	var mm := hud.get_node("Minimap") as Control
	_ok(not panel.get_global_rect().intersects(mm.get_global_rect()), "style-paneel %s niet over de minimap %s" % [panel.get_global_rect(), mm.get_global_rect()])
	_ok(not (hud.get_node("StreakSlots") as CanvasItem).visible, "geen killstreak-kolom in de style-trial")

	# Vallen: terug naar de start, combo weg, klok loopt door.
	Game.combo_move(my_id, Combo.SLIDE)
	_ok(Combo.active(Game.combo_of(my_id)), "nieuwe combo open")
	var left: float = run.time_left
	me.global_position = Vector3(me.global_position.x, run.fall_y - 1.0, me.global_position.z)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_ok(int(run.falls) == 1 and me.global_position.y > run.fall_y, "vallen zet je terug")
	_ok(Game.combo_of(my_id).is_empty(), "vallen kost de combo")
	_ok(run.running and float(run.time_left) < left, "de klok loopt door na een val")

	# Tijd op met een open combo: die telt niet, de 210 wel.
	Game.combo_move(my_id, Combo.DIVE)
	run.time_left = 0.01
	await get_tree().physics_frame
	await get_tree().physics_frame
	_ok(run.finished_run and not run.running, "de tijd is op")
	_ok(not Game._round_active, "ronde niet meer live")
	_ok(Game.combo_of(my_id).is_empty(), "open combo vervalt bij nul")
	_ok(int(run.points) == 210, "eindstand 210 (nu %d)" % int(run.points))
	_ok(results.size() == 1 and int(results[0][0]) == 210 and bool(results[0][1]), "finished(210, record)")
	_ok(Trials.style_best(&"quay") == 210 and int(run.best) == 210, "record opgeslagen")
	Game.combo_move(my_id, Combo.WALLRUN)
	_ok(Game.combo_of(my_id).is_empty(), "na de tijd geen combo meer")
	await get_tree().process_frame
	_ok(String(main.trials_hud._result.text).begins_with("NEW RECORD"), "HUD: NEW RECORD (%s)" % main.trials_hud._result.text)
	_ok(run.result_status() == &"record", "status: record")
	var end := main.trials_hud.get_node("EndPanel") as Control
	_ok(end.visible, "eindscherm in beeld")
	# #596: de score staat er één keer; klok, trucwoord en combo-meter (BAILED) wijken voor de kaart.
	_ok(not main.trials_hud._end_best.visible, "eindscherm: geen tweede score bij een record (%s)" % main.trials_hud._end_best.text)
	_ok(not panel.visible, "eindscherm: het paneel met klok en score is weg")
	await get_tree().process_frame
	_ok(hud.combo_meter != null and hud.combo_meter.visibility_layer == 0 and hud.trick.visibility_layer == 0, "eindscherm: geen combo-meter of trucwoord eromheen")
	_ok(String(main.trials_hud._end_hint.text).contains("BACKSPACE"), "eindscherm: de echte toets (%s)" % main.trials_hud._end_hint.text)
	PadInput.active = true
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(not String(main.trials_hud._end_hint.text).contains("BACKSPACE"), "... en met een controller die van de controller (%s)" % main.trials_hud._end_hint.text)
	PadInput.active = false
	_ok(String(main.trials_hud._end_score.text) == "210 style", "eindscherm: score (%s)" % main.trials_hud._end_score.text)

	# Na het einde: de klok staat stil en losse toetsen (R, Spatie, wegrennen) beginnen niets opnieuw.
	await _key(KEY_R)
	await _key(KEY_SPACE)
	me.global_position = run._start + Vector3(4.0, 0.0, 4.0)
	for i in 20:
		await get_tree().physics_frame
	_ok(run.finished_run and not run.running and float(run.time_left) == 0.0 and int(run.points) == 210, "na het einde: klok stil, geen herstart door een losse toets")
	_ok(end.visible and String(main.trials_hud._clock.text) == "0.0s", "eindscherm blijft, klok op 0.0s")

	# Opnieuw: style_restart vasthouden (RESTART_HOLD), één keer per druk.
	Input.action_press("style_restart")
	for i in int(ceil(run.RESTART_HOLD * 60.0)) + 6:
		await get_tree().physics_frame
	var after_hold: bool = not run.finished_run and not run.running and is_equal_approx(float(run.time_left), Trials.STYLE_TIME)
	Input.action_release("style_restart")
	await get_tree().physics_frame
	await get_tree().process_frame
	_ok(after_hold, "style_restart %.1f s vasthouden begint opnieuw" % run.RESTART_HOLD)
	_ok(not end.visible and panel.visible and main.trials_hud._hint.visible, "eindscherm weg na herstart, klok en toetsen terug")
	await get_tree().process_frame
	_ok(hud.combo_meter.visibility_layer == 1, "... en de combo-meter mag weer")
	_ok(not run.finished_run and not run.running and is_equal_approx(float(run.time_left), Trials.STYLE_TIME) and int(run.points) == 0, "herstart zet de run terug")
	_ok(me.global_position.distance_to(run._start) < 0.5, "herstart zet je op de start")
	var alive := 0
	for t in run.targets:
		if not t.is_dead:
			alive += 1
			_ok(t.global_position.distance_to(me.global_position) >= Trials.STYLE_TARGET_GAP, "%s na herstart niet bij de speler" % t.display_name)
	_ok(alive == Trials.STYLE_TARGETS, "alle doelen staan weer")

	# Een tweede, slechtere run: geen record.
	me.global_position = run._start + Vector3(0.0, 0.0, 3.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_ok(run.running, "tweede run start")
	run.time_left = 0.01
	await get_tree().physics_frame
	await get_tree().physics_frame
	_ok(results.size() == 2 and int(results[1][0]) == 0 and not bool(results[1][1]), "0 punten: geen record")
	_ok(Trials.style_best(&"quay") == 210, "het record blijft 210")
	await get_tree().process_frame
	_ok(run.result_status() == &"no_score", "status: geen score")
	_ok(String(main.trials_hud._end_best.text) == "No combo landed on a target", "eindscherm zegt het bij 0 (%s)" % main.trials_hud._end_best.text)
	run.points = 120 # onder het record
	_ok(run.result_status() == &"below_best", "status: onder het record")
	run.points = 0

	# Terug naar het menu: alles weg.
	main._leave_to_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(main.trials == null and not Game.trials, "Trials uit na het menu")
	_ok(not Game._round_active, "ronde niet live na het menu")
	var bots := 0
	for c in main.players_root.get_children():
		if c is Player and (c as Player).is_bot and not c.is_queued_for_deletion():
			bots += 1
	_ok(bots == 0, "geen doelen meer (nu %d)" % bots)
	_ok((hud.get_node("StreakSlots") as CanvasItem).visible, "killstreak-kolom terug na de trial")

	# Een gewone Trials-run daarna bouwt geen combo's.
	main._play_trials(0, &"townhouses")
	for i in 30:
		await get_tree().physics_frame
	var me2: Player = Game.player_for_peer(main.multiplayer.get_unique_id())
	_ok(main.trials != null and main.trials.get_script() == load("res://scripts/trials_run.gd"), "daarna een gewone Trials-run")
	_ok(not Game._round_active, "Trials: ronde niet live")
	await _test_trials_hud(main, hud)
	if me2 != null:
		Game.combo_move(me2.peer_id, Combo.WALLRUN)
		_ok(Game.combo_of(me2.peer_id).is_empty(), "Trials: geen combo")
	main._leave_to_menu()
	await get_tree().process_frame
	main._play_tutorial()
	for i in 30:
		await get_tree().physics_frame
	_ok(main.tutorial_hud != null and not (hud.get_node("StreakSlots") as CanvasItem).visible, "geen killstreak-kolom in de tutorial")
	main._leave_to_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	_ok((hud.get_node("StreakSlots") as CanvasItem).visible, "... en terug in het menu staat hij weer aan")
	main.queue_free()
	await get_tree().process_frame


## #596: the Trials panel lay on top of the minimap, with a killstreak column nobody can use beside it.
func _test_trials_hud(main: Node, hud: Node) -> void:
	var run: Node = main.trials
	run.best = 41230
	main.trials_hud._on_finished(40110, true) # the tallest it gets: every line plus the result
	for i in 3:
		await get_tree().process_frame
	var panel := (main.trials_hud.get_node("TrialsPanel") as Control).get_global_rect()
	var mm := (hud.get_node("Minimap") as Control).get_global_rect()
	_ok(not panel.intersects(mm), "Trials-paneel %s niet over de minimap %s" % [panel, mm])
	_ok(panel.end.y < get_viewport().get_visible_rect().size.y * 0.5, "Trials-paneel blijft boven het richtkruis (%s)" % panel)
	_ok(not (hud.get_node("StreakSlots") as CanvasItem).visible, "geen killstreak-kolom in Trials")
	_ok(String(main.trials_hud._result.text) == "NEW RECORD", "Trials: de tijd staat er een keer, op de klok (%s)" % main.trials_hud._result.text)
	main.trials_hud._on_line_switched(0)
