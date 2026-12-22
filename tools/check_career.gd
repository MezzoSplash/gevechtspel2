extends Node
## #428: stats en uitdagingen tussen sessies.
## - CareerStats los: kills tegen spelers en bots apart, per wapen/trick/map, style, combo, uitdagingen
##   (voortgang, afgekapt, één keer gemeld), labels uit de killfeed terug naar ids, opslaan en teruglezen,
##   een oude versie of een kapot bestand begint opnieuw.
## - Een gescripte offline match: een echte kill via Combat.register_kill, killfeed-regels met bekende
##   tricks (zoals een client ze krijgt), een trick-uitbetaling, een gelande combo, een death, een kill van
##   iemand anders en een kill in Trials (die twee tellen niet), en de verwachte tellerstanden. De tiende
##   SURF KILL meldt de uitdaging in de HUD, één keer.
## - Het menu: de CAREER-regel op de kaart, het Career-scherm met STATS en CHALLENGES, CLIPS en terug.
## Schrijft in user://career_check.json, nooit in de echte stand.
##   godot --headless --path . res://tools/check_career.tscn   → "CAREER CHECK: OK"
const SCRATCH := "user://career_check.json"
var fails := 0
var checks := 0


func _ok(c: bool, msg: String) -> void:
	checks += 1
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _clean() -> void:
	for tail: String in ["", ".tmp", ".bak", ".bak2", ".bak3"]:
		if FileAccess.file_exists(SCRATCH + tail):
			DirAccess.remove_absolute(SCRATCH + tail)


func _ready() -> void:
	_clean()
	CareerStats.path = SCRATCH
	CareerTracker.record_headless = true
	_pure()
	await _match()
	CareerTracker.record_headless = false
	_clean()
	CareerStats.path = CareerStats.PATH
	print("CAREER CHECK: %s (%d checks, %d failures)" % ["OK" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)


func _challenge(id: String) -> Dictionary:
	for c in CareerStats.CHALLENGES:
		if str(c.id) == id:
			return c
	return {}


func _pure() -> void:
	var d := CareerStats.fresh()
	CareerStats.record_kill(d, "sniper", ["longshot", "noscope"], true, "quay")
	CareerStats.record_kill(d, "sniper", ["longshot"], false, "quay")
	CareerStats.record_kill(d, "shotgun", [], true, "rooftops")
	_ok(int(d.kills.p) == 1 and int(d.kills.b) == 2, "kills: 1 tegen spelers, 2 tegen bots")
	_ok(int(d.weapons.sniper.p) == 1 and int(d.weapons.sniper.b) == 1, "sniper: 1 + 1")
	_ok(int(d.tricks.longshot.p) == 1 and int(d.tricks.longshot.b) == 1 and int(d.tricks.noscope.b) == 1, "tricks per soort, spelers en bots apart")
	_ok(int(d.trick_weapon["longshot@sniper"]) == 2, "trick per wapen telt beide")
	_ok(int(d.maps.quay) == 2 and int(d.maps.rooftops) == 1, "per map")
	_ok(CareerStats.top(d.weapons, 5) == ["sniper", "shotgun"], "top: meeste eerst (%s)" % [CareerStats.top(d.weapons, 5)])
	CareerStats.record_style(d, 300)
	CareerStats.record_style(d, 1200)
	CareerStats.record_style(d, 0)
	CareerStats.record_combo(d, 900)
	CareerStats.record_combo(d, 400)
	_ok(int(d.style) == 1500 and int(d.best_trick) == 1200 and int(d.best_combo) == 900, "style, beste trick en beste combo")
	var ls := _challenge("longshot_sniper25")
	_ok(CareerStats.progress(d, ls) == 2 and not CareerStats.is_complete(d, ls), "25 LONGSHOTs met de sniper: 2")
	for i in 30:
		CareerStats.record_kill(d, "sniper", ["longshot"], true, "quay")
	_ok(CareerStats.progress(d, ls) == 25, "voortgang is afgekapt op het doel")
	var nw := CareerStats.take_new_done(d)
	_ok(nw.size() == 1 and str(nw[0].id) == "longshot_sniper25", "de uitdaging is één keer nieuw (%d)" % nw.size())
	_ok(CareerStats.take_new_done(d).is_empty(), "en daarna niet meer")
	var lg := CareerStats.CHALLENGES.filter(func(c: Dictionary) -> bool: return str(c.id) == "longshot_sniper25")
	_ok(lg.size() == 1, "de uitdaging staat één keer in de lijst")
	CareerStats.record_kill(d, "rifle", ["longshot"], true, "quay")
	_ok(int(d.trick_weapon["longshot@sniper"]) == 32, "een LONGSHOT met de rifle telt niet voor de sniper-uitdaging")
	_ok(CareerStats.trick_ids_from_label("NOSCOPE + SURF KILL") == ["noscope", "surf"], "killfeed-labels terug naar ids")
	_ok(CareerStats.trick_ids_from_label("YEET ×2 + 360 NOSCOPE") == ["yeet2", "360noscope"], "ook labels met spaties en ×2")
	_ok(CareerStats.trick_ids_from_label("").is_empty() and CareerStats.trick_ids_from_label("ONZIN").is_empty(), "leeg of onbekend geeft niets")
	# opslaan en teruglezen
	_ok(CareerStats.save_stats(d), "opslaan lukt")
	var back := CareerStats.load_stats()
	_ok(int(back.kills.b) == int(d.kills.b) and int(back.trick_weapon["longshot@sniper"]) == 32 and int(back.best_combo) == 900
		and (back.done as Array).has("longshot_sniper25"), "teruglezen geeft dezelfde stand")
	var f := FileAccess.open(SCRATCH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": CareerStats.VERSION + 1, "kills": {"p": 99, "b": 0}}))
	f.close()
	_ok(CareerStats.total_kills(CareerStats.load_stats()) == 0, "een andere versie begint opnieuw")
	# #576: opslaan gaat via een tijdelijk bestand, en wat we niet kunnen lezen blijft bewaard.
	_ok(CareerStats.save_stats(CareerStats.fresh()), "opslaan na een andere versie lukt")
	_ok(FileAccess.get_file_as_string(SCRATCH + ".bak").contains("99"), "de andere versie staat nog in .bak")
	_ok(not FileAccess.file_exists(SCRATCH + ".tmp"), "er blijft geen tijdelijk bestand achter")
	var src := FileAccess.get_file_as_string("res://shared/career_stats.gd")
	_ok(src.contains("rename_absolute(tmp, path)"), "opslaan schrijft eerst een tijdelijk bestand en hernoemt dan")
	f = FileAccess.open(SCRATCH, FileAccess.WRITE)
	f.store_string("{kapot")
	f.close()
	_ok(CareerStats.total_kills(CareerStats.load_stats()) == 0, "een kapot bestand begint opnieuw")
	CareerStats.load_stats()
	_ok(FileAccess.get_file_as_string(SCRATCH + ".bak2") == "{kapot", "het kapotte bestand staat in .bak2")
	_ok(FileAccess.get_file_as_string(SCRATCH + ".bak").contains("99"), "en heeft .bak niet overschreven")
	DirAccess.remove_absolute(SCRATCH)
	_ok(CareerStats.total_kills(CareerStats.load_stats()) == 0, "zonder bestand: lege stand")


func _match() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(0.6).timeout
	var tracker := get_tree().get_first_node_in_group("career_tracker") as CareerTracker
	_ok(tracker != null, "de game heeft een CareerTracker")
	if tracker == null:
		return
	var menu = main.get_node("CanvasLayer/Menu")
	Game.last_bots = 3
	Game.bot_count = 3
	menu.set_match_choice(&"townhouses", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	var me: Player = null
	for i in 200:
		await get_tree().create_timer(0.1).timeout
		me = Game.player_for_peer(multiplayer.get_unique_id())
		if me != null and me.weapon != null and not Game.play_locked() and Game._round_active:
			break
	if me == null:
		_ok(false, "er start een ronde")
		return
	if main.class_select != null and main.class_select.is_open():
		main.class_select.close_silently()
	Game.pause_open = false
	var my_id := tracker.my_peer()
	var my_name := tracker.my_name()
	var bot_id := 0
	var bot_name := ""
	var bot2_name := ""
	for id in Game.scores.keys():
		if int(id) < 0:
			if bot_id == 0:
				bot_id = int(id)
				bot_name = str(Game.scores[id].name)
			elif bot2_name == "":
				bot2_name = str(Game.scores[id].name)
	_ok(bot_id < 0 and bot2_name != "", "er zijn bots (%s, %s)" % [bot_name, bot2_name])
	_ok(tracker.is_bot_name(bot_name) and not tracker.is_bot_name(my_name), "een bot is te herkennen aan zijn naam")
	var s := tracker.stats
	_ok(CareerStats.total_kills(s) == 0, "de stand begint leeg")

	# 1. een echte kill via de authority
	Combat.register_kill(Game, my_id, bot_id, &"sniper")
	await get_tree().process_frame
	_ok(int(s.kills.b) == 1 and int(s.kills.p) == 0, "een echte kill op een bot telt als bot-kill (%s)" % [s.kills])
	_ok(int((s.weapons.get("sniper", {}) as Dictionary).get("b", 0)) == 1, "met de sniper")
	_ok(int(s.maps.get("townhouses", 0)) == 1, "op townhouses")

	# 2. killfeed-regels met bekende tricks, zoals een client ze krijgt
	Game._emit_kill_feed(my_name, bot_name, &"rifle", 0, 0, "NOSCOPE + SURF KILL")
	Game.register_participant(2, "Henk", 1)
	Game._emit_kill_feed(my_name, "Henk", &"shotgun", 0, 1, "SURF KILL")
	_ok(int(s.kills.b) == 2 and int(s.kills.p) == 1, "Henk (peer 2) telt als speler (%s)" % [s.kills])
	_ok(int(s.tricks.surf.b) == 1 and int(s.tricks.surf.p) == 1 and int(s.tricks.noscope.b) == 1, "SURF KILL 1 + 1, NOSCOPE 1")
	_ok(int(s.weapons.shotgun.p) == 1 and int(s.trick_weapon["surf@shotgun"]) == 1, "shotgun tegen een speler, met SURF KILL")
	# 3. niet van mij, en niet in Trials
	Game._emit_kill_feed(bot_name, bot2_name, &"rifle", 0, 0, "SURF KILL")
	Game.trials = true
	Game._emit_kill_feed(my_name, bot_name, &"rifle", 0, 0, "SURF KILL")
	Game._apply_trick(my_id, bot_id, "surf", 5000, 1.0, 5000, 900, false)
	Game.trials = false
	_ok(CareerStats.total_kills(s) == 3 and int(s.tricks.surf.b) == 1, "een kill van een bot en een kill in Trials tellen niet")
	_ok(int(s.style) == 0, "style in Trials telt niet")
	# 4. death, style, combo
	Game._emit_kill_feed(bot_name, my_name, &"rifle", 0, 0, "")
	_ok(int(s.deaths) == 1, "een death")
	Game._apply_trick(my_id, bot_id, "noscope,surf", 450, 1.0, 450, 901, false)
	Game._apply_trick(bot_id, my_id, "surf", 999, 1.0, 999, 902, false)
	_ok(int(s.style) == 450 and int(s.best_trick) == 450, "eigen style telt, die van een bot niet (%d)" % int(s.style))
	Game._apply_combo([1200, 1.0, 0.0, "SLIDE > WALLRUN", "landed", 1200])
	Game._apply_combo([300, 1.0, 0.0, "SLIDE", "bailed", 0])
	_ok(int(s.best_combo) == 1200, "een gelande combo telt, een gevallen niet")
	# 5. de tiende SURF KILL haalt de uitdaging, één melding
	var got: Array = []
	tracker.challenge_done.connect(func(c: Dictionary) -> void: got.append(str(c.id)))
	for i in 7: # er zijn er al 2 (stap 2)
		Game._emit_kill_feed(my_name, bot_name, &"smg", 0, 0, "SURF KILL")
	_ok(got.is_empty(), "na 9 SURF KILLs nog geen melding")
	Game._emit_kill_feed(my_name, bot_name, &"smg", 0, 0, "SURF KILL")
	Game._emit_kill_feed(my_name, bot_name, &"smg", 0, 0, "SURF KILL")
	_ok(got == ["surf10"], "de tiende meldt 10 SURF KILLs, de elfde niet opnieuw (%s)" % [got])
	var hud := get_tree().get_first_node_in_group("hud")
	_ok(hud != null and str(hud.notice_text()).find("10 SURF KILLs") >= 0, "de HUD meldt het (%s)" % (str(hud.notice_text()) if hud else "-"))
	# 6. opgeslagen
	tracker.flush()
	var disk := CareerStats.load_stats()
	_ok(CareerStats.total_kills(disk) == CareerStats.total_kills(s) and int(disk.deaths) == 1 and (disk.done as Array).has("surf10"),
		"de stand staat op schijf (%d kills)" % CareerStats.total_kills(disk))

	# 7. het menu
	main._leave_to_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	MenuDailyCard.refresh(menu)
	var card := menu.get_node_or_null(MenuDailyCard.NAME) as Control
	var line := card.find_child("CareerLine", true, false) as Label if card else null
	var kills := CareerStats.total_kills(s)
	_ok(line != null and line.text == "%d kills  ·  1 / %d challenges" % [kills, CareerStats.CHALLENGES.size()],
		"de CAREER-regel toont kills en uitdagingen (%s)" % (line.text if line else "-"))
	MenuDailyCard.career_button(menu).pressed.emit()
	await get_tree().process_frame
	var cv: CareerView = menu.career_view
	_ok(cv != null and cv.is_visible_in_tree() and cv.tab == "stats", "OPEN toont Career, op STATS")
	_ok(get_viewport().gui_get_focus_owner() == cv.tab_button("stats"), "de focus staat op de STATS-tab")
	var lines := cv.stat_lines()
	_ok(lines[0][1] == "%d  ·  1 vs players  ·  %d vs bots" % [kills, kills - 1], "Kills met spelers en bots apart (%s)" % lines[0][1])
	_ok(lines[1][1] == "1", "Deaths 1")
	_ok(cv.find_child("Stats", true, false) != null, "de STATS-tab is gebouwd")
	cv.tab_button("challenges").pressed.emit()
	await get_tree().process_frame
	var surf := cv.find_child("Challenge_surf10", true, false)
	_ok(surf != null and (surf.find_child("Amount", true, false) as Label).text == "DONE", "CHALLENGES: 10 SURF KILLs is DONE")
	var combo := cv.find_child("Challenge_combo2000", true, false)
	_ok(combo != null and (combo.find_child("Amount", true, false) as Label).text == "1 200 / 2 000", "de combo-uitdaging toont 1 200 / 2 000 (%s)"
		% ((combo.find_child("Amount", true, false) as Label).text if combo else "-"))
	await get_tree().process_frame
	var scroll := cv.find_child("Scroll", false, false) as Control
	var last := cv.find_child("Challenge_style25k", true, false) as Control
	_ok(scroll != null and last != null and last.get_global_rect().end.y <= scroll.get_global_rect().end.y + 0.5,
		"alle %d challenges passen zonder scrollen (een controller kan niet scrollen)" % CareerStats.CHALLENGES.size())
	_ok(cv.back_button().focus_neighbor_top == cv.back_button().get_path_to(cv.tab_button("challenges")), "Back ↑ gaat naar de open tab")
	cv.tab_button("clips").pressed.emit()
	await get_tree().process_frame
	_ok(menu.clips_view.is_visible_in_tree(), "CLIPS opent het Clips-scherm")
	menu.clips_view.back_pressed.emit()
	await get_tree().process_frame
	_ok(cv.is_visible_in_tree(), "Back in Clips komt op Career uit")
	cv.back_pressed.emit()
	await get_tree().process_frame
	_ok(menu.get_node("Center/Home").is_visible_in_tree(), "Back in Career komt op home uit")
	main.queue_free()
	await get_tree().process_frame
