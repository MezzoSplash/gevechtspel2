extends "res://tools/_check_base.gd"
## #426, tweede client van tools/net_master.sh: de online ranglijst met een echte master.
## 1. Een andere speler ("Zed") zet via Game.master een tijd op Townhouses lijn 0.
## 2. Trials via Main op die lijn: de HUD toont het wereldrecord van Zed en de gouden ghost komt binnen.
## 3. De pawn loopt de lijn (de check zet hem elke tick verder, sneller dan Zed); de finish gaat naar de
##    master, die hem goedkeurt, en de HUD zegt daarna "World #1 of 2".
## 0. Vooraf, op het home-scherm: "Daisy" zet een dagrun op de lijn van vandaag en de DAILY TRIAL-kaart
##    toont daarna haar tijd als wereldrecord van vandaag ("WorldBest").


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	Trials.clear_all()
	await _check_daily_card(main)
	var reply := await _submit_other()
	_ok(bool(reply.get("ok", false)) and int(reply.get("rank", 0)) == 1, "another player's run is on the board (%s)" % str(reply))
	main._play_trials(0, &"townhouses")
	var run: Node = null
	for i in 100:
		await get_tree().physics_frame
		if main.trials != null and main.trials.get("online") != null:
			run = main.trials
			break
	_ok(run != null, "Trials starts with its online part")
	if run == null:
		_end()
		return
	var online: Node = run.online
	var world: Label = main.trials_hud.find_child("World", true, false)
	for i in 100:
		await get_tree().create_timer(0.05).timeout
		if online.state == "ok" and not (run._world_data as PackedFloat32Array).is_empty():
			break
	_ok(online.state == "ok", "the board answered (%s)" % online.state)
	_ok(not (run._world_data as PackedFloat32Array).is_empty(), "the world #1 ghost came in")
	await get_tree().process_frame
	_ok(world != null and world.text.contains("record") and world.text.contains("Zed"), "the HUD shows the world record: %s" % (world.text if world else "-"))
	await _walk(run)
	_ok(run.finished_run, "the walked run finishes (%d ms)" % int(run.run_ms))
	for i in 100:
		await get_tree().create_timer(0.05).timeout
		if not (online.last_submit as Dictionary).is_empty() and online.state == "ok" and online.line_board.has("you"):
			break
	_ok(bool((online.last_submit as Dictionary).get("ok", false)), "the master accepted the run (%s)" % str(online.last_submit))
	_ok(int((online.line_board.get("you", {}) as Dictionary).get("rank", 0)) == 1, "the run is now world #1")
	await get_tree().process_frame
	_ok(world != null and world.text.contains("#1 of 2"), "the HUD says so: %s" % (world.text if world else "-"))
	_end()


func _end() -> void:
	print("NET BOARD CLIENT: %s" % ("OK" if fails == 0 else "FAIL"))
	get_tree().quit(0 if fails == 0 else 1)


## De dagkaart op home: eerst geen tijden, na Daisy's dagrun haar tijd als wereldrecord van vandaag.
func _check_daily_card(main: Node) -> void:
	var menu: MainMenu = main.get_node("CanvasLayer/Menu")
	var card := menu.get_node_or_null(MenuDailyCard.NAME)
	_ok(card != null, "the home screen has the daily card")
	if card == null:
		return
	var world := card.find_child("WorldBest", true, false) as Label
	# Het menu vroeg bij het bouwen het standaardadres; --master-server geldt pas daarna. Terug naar home
	# vraagt opnieuw, en een laat antwoord van dat eerste verzoek telt niet meer. Kwam dat eerste antwoord
	# al vóór de refresh (de echte master met een dagrecord van vandaag), dan stond die tekst er al en las
	# _until meteen die oude regel: eerst leegmaken, dan telt alleen het antwoord van de lokale master.
	world.visible = false
	world.text = ""
	MenuDailyCard.refresh(menu)
	await _until(func() -> bool: return world.visible)
	_ok(world.visible and world.text.contains("no times yet"), "an empty day board reads so: %s" % world.text)
	var date := Trials.today()
	var pick := Trials.daily_pick(date)
	var reply := await _submit_other(StringName(pick.map), int(pick.line), "Daisy", "d".repeat(32), date)
	_ok(int(reply.get("daily_rank", 0)) == 1, "Daisy's run is on today's board (%s)" % str(reply))
	MenuDailyCard.refresh(menu)
	await _until(func() -> bool: return world.text.contains("Daisy"))
	_ok(world.visible and world.text.contains("record") and world.text.contains("Daisy"),
		"the daily card shows today's world record: %s" % world.text)
	_ok(world.get_global_rect().end.x <= card.get_global_rect().end.x + 0.5 and
		world.get_global_rect().end.y <= card.get_global_rect().end.y + 0.5, "the line stays inside the card")


func _until(cond: Callable) -> void:
	for i in 100:
		if cond.call():
			return
		await get_tree().create_timer(0.05).timeout


## Een run van een ander, langzaam (6 m/s) over de hints van de lijn, zoals trials_run.gd hem opneemt.
func _submit_other(map := &"townhouses", line := 0, who := "Zed", id := "f".repeat(32), daily := "") -> Dictionary:
	var cps: Array = Trials.load_lines(map)[line].checkpoints
	var pos: Vector3 = cps[0]
	var g := PackedFloat32Array()
	var splits := PackedInt32Array()
	var next := 1
	var tick := 0
	while next < cps.size():
		tick += 1
		pos = pos.move_toward(cps[next], 6.0 / 60.0)
		if tick % 2 == 0:
			g.append_array([pos.x, pos.y, pos.z, 0.0])
		if Vector2(pos.x - cps[next].x, pos.z - cps[next].z).length() <= Trials.PICK_M:
			splits.append(roundi(float(tick) * 1000.0 / 60.0))
			next += 1
	var st := {"done": false, "reply": {}}
	var req := {"op": "submit", "map": String(map), "line": line, "ms": splits[splits.size() - 1],
		"splits": Array(splits), "id": id, "n": who, "g": Marshalls.raw_to_base64(g.to_byte_array())}
	if daily != "":
		req["daily"] = daily
	Game.master.request(req,
		func(r: Dictionary) -> void:
			st.reply = r
			st.done = true)
	for i in 120:
		if st.done:
			break
		await get_tree().create_timer(0.05).timeout
	return st.reply


## De pawn over de checkpoints van de runner (de vloer eronder), 11 m/s, zonder eigen physics.
func _walk(run: Node) -> void:
	var p: Player = run.player
	p.set_physics_process(false)
	var cps: Array = run.checkpoints
	var at: Vector3 = cps[0]
	for i in range(1, cps.size()):
		while at.distance_to(cps[i]) > 0.01 and not run.finished_run:
			at = at.move_toward(cps[i], 11.0 / 60.0)
			p.global_position = at
			await get_tree().physics_frame
	for j in 3:
		await get_tree().physics_frame
