extends "res://tools/_check_base.gd"
## #553 headless: een style-trial waarvan de klok vanzelf afloopt, zonder time_left aan te raken. De run
## start met een echte W-toets, een combo landt op een doel (de echte schadeweg), de klok loopt de volle
## 30 s af en daarna wordt nog 10 s gekeken of iets de run, de klok, de punten, de opslag of de speler
## terugzet (respawn, _round_active, matchklok, HUD). Daarna dezelfde run zonder geland combo: 0 punten,
## niets opgeslagen en het eindscherm zegt waarom.
##   godot --headless --path . res://tools/check_style_trial_clock.tscn   → exit 0
## De echte trials.cfg van deze machine wordt vooraf bewaard en achteraf teruggezet.

const OBSERVE_S := 10.0

var _saved_cfg := PackedByteArray()
var _had_cfg := false
var main: Node
var run: Node
var me: Player
var results: Array = []
var starts := 0


func _ready() -> void:
	_had_cfg = FileAccess.file_exists(Trials.SAVE_PATH)
	if _had_cfg:
		_saved_cfg = FileAccess.get_file_as_bytes(Trials.SAVE_PATH)
	ConfigFile.new().save(Trials.SAVE_PATH)
	await get_tree().process_frame
	await _run()
	_restore()
	print("STYLE TRIAL CLOCK CHECK: %s" % ["OK" if fails == 0 else "FAIL"])
	finish()


func _restore() -> void:
	if _had_cfg:
		var f := FileAccess.open(Trials.SAVE_PATH, FileAccess.WRITE)
		f.store_buffer(_saved_cfg)
		f.close()
	elif FileAccess.file_exists(Trials.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Trials.SAVE_PATH))


func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


func _saved() -> int:
	var cfg := ConfigFile.new()
	cfg.load(Trials.SAVE_PATH)
	return int(cfg.get_value(Trials.STYLE_SECTION, "quay", 0))


## Echt weglopen van de start: een looptoets vasthouden tot de klok loopt (W, en staat daar een muur, S/A/D).
func _walk_off() -> bool:
	for code in [KEY_W, KEY_S, KEY_A, KEY_D]:
		_key(code, true)
		for i in 90:
			await get_tree().physics_frame
			if run.running:
				break
		_key(code, false)
		if run.running:
			break
	return bool(run.running)


## De klok laat zich vanzelf aflopen; elke frame: nooit omhoog, nooit terug naar 30.
func _run_out(label: String) -> void:
	var prev: float = run.time_left
	var went_up := false
	var frames := 0
	while not run.finished_run and frames < 60 * 40:
		await get_tree().physics_frame
		frames += 1
		if float(run.time_left) > prev + 0.0001:
			went_up = true
		prev = run.time_left
	_ok(run.finished_run, "%s: de klok loopt vanzelf af (%d frames, %.1f s)" % [label, frames, frames / 60.0])
	_ok(not went_up, "%s: de klok ging nooit terug omhoog" % label)
	_ok(frames >= int((Trials.STYLE_TIME - 1.0) * 60.0), "%s: de volle tijd gespeeld, niet ingekort" % label)


## Na het einde OBSERVE_S kijken of iets terugzet.
func _observe(label: String, pts: int, saved: int) -> void:
	var pos := me.global_position
	var n_res := results.size()
	var n_starts := starts
	var bad := ""
	for i in int(OBSERVE_S * 60.0):
		await get_tree().physics_frame
		if not run.finished_run or run.running:
			bad = "run niet meer af (frame %d)" % i
		elif float(run.time_left) != 0.0:
			bad = "klok terug op %.2f (frame %d)" % [run.time_left, i]
		elif int(run.points) != pts:
			bad = "punten %d (frame %d)" % [run.points, i]
		elif Game._round_active:
			bad = "ronde weer live (frame %d)" % i
		elif _saved() != saved:
			bad = "opslag %d (frame %d)" % [_saved(), i]
		elif me.is_dead or me.global_position.distance_to(pos) > 1.0:
			bad = "speler verplaatst of dood (frame %d)" % i
		if bad != "":
			break
	_ok(bad == "", "%s: %.0f s na het einde zet niets de run terug %s" % [label, OBSERVE_S, bad])
	_ok(results.size() == n_res and starts == n_starts, "%s: geen tweede finished of run_started" % label)
	await get_tree().process_frame
	var end := main.trials_hud.get_node("EndPanel") as Control
	_ok(end.visible, "%s: eindscherm staat er nog" % label)


func _run() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.0).timeout
	main._play_style(&"quay")
	for i in 100:
		await get_tree().physics_frame
		if main.trials != null and main.trials.has_method("result_status"):
			run = main.trials
			break
	_ok(run != null, "de style-trial start via Main")
	if run == null:
		return
	run.finished.connect(func(p: int, r: bool) -> void: results.append([p, r]))
	run.run_started.connect(func() -> void: starts += 1)
	me = Game.player_for_peer(main.multiplayer.get_unique_id())
	if main.class_select.is_open():
		main.class_select._pick(0) # de klassekeuze, zoals een klik
	for i in 5:
		await get_tree().process_frame
	_ok(not Game.pause_open, "de klassekeuze is dicht")

	# Run 1: een combo landt op een doel, dan loopt de klok vanzelf af.
	_ok(await _walk_off(), "run 1: W start de klok")
	var t0: Player = run.targets[0]
	Game.combo_move(me.peer_id, Combo.WALLRUN)
	Game.combo_move(me.peer_id, Combo.WALLJUMP)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(String(main.trials_hud._pending.text).begins_with("Open combo +"), "HUD: open combo telt nog niet (%s)" % main.trials_hud._pending.text)
	t0.apply_hit(t0.global_position + Vector3.UP, Vector3.UP, 999.0, false, me.peer_id, &"rifle")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var pts: int = run.points
	_ok(pts > 0, "run 1: combo geland (%d)" % pts)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(String(main.trials_hud._pending.text) == "", "HUD: na het landen geen open combo meer")
	await _run_out("run 1")
	_ok(results.size() == 1 and int(results[0][0]) == pts and bool(results[0][1]), "run 1: finished(%d, record) (%s)" % [pts, results])
	_ok(_saved() == pts and int(run.best) == pts, "run 1: opgeslagen in trials.cfg (%d)" % _saved())
	_ok(run.result_status() == &"record", "run 1: status record")
	await _observe("run 1", pts, pts)

	# Run 2: alleen bewegen, de combo landt nooit op een doel; de klok loopt weer vanzelf af.
	Input.action_press("style_restart")
	for i in int(ceil(run.RESTART_HOLD * 60.0)) + 6:
		await get_tree().physics_frame
	Input.action_release("style_restart")
	await get_tree().physics_frame
	_ok(not run.finished_run and not run.running, "herstart met style_restart")
	_ok(await _walk_off(), "run 2: W start de klok")
	Game.combo_move(me.peer_id, Combo.WALLRUN)
	await _run_out("run 2")
	_ok(results.size() == 2 and int(results[1][0]) == 0 and not bool(results[1][1]), "run 2: finished(0, geen record) (%s)" % [results])
	_ok(_saved() == pts, "run 2: het record van run 1 blijft (%d)" % _saved())
	await get_tree().process_frame
	_ok(run.result_status() == &"no_score", "run 2: status geen score")
	_ok(String(main.trials_hud._end_status.text) == "No score: no combo landed on a target", "run 2: eindscherm zegt waarom (%s)" % main.trials_hud._end_status.text)
	await _observe("run 2", 0, pts)

	main._leave_to_menu()
	await get_tree().process_frame
	main.queue_free()
	await get_tree().process_frame
