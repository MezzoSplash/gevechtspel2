extends "res://tools/_check_base.gd"
## #596: what the HUD does not draw while you can do nothing with it, through a real match. Behind the class
## picker and the pause menu: nothing at all, also with the tree stopped. Dead: no trick word, popup, combo
## meter or crosshair, but a flag row instead of the popup, and one line that says when you are back. The
## same trick and combo while dead still count, sound and save exactly as while alive. Then the pause
## score with your own team left and the picker's one line.
##   godot --headless --path . res://tools/check_hud_quiet.tscn

const SAVED := ["style", "best_trick", "best_combo"]

var main: Node
var hud: Hud
var tracker: CareerTracker


func _ready() -> void:
	CareerTracker.record_headless = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(0.6).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.last_bots = 1
	Game.bot_count = 1
	menu.set_match_choice(&"quay", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	hud = main.get_node("CanvasLayer/Hud")
	tracker = get_tree().get_first_node_in_group("career_tracker")
	await get_tree().create_timer(0.5).timeout
	_picker()
	for i in 200:
		await get_tree().create_timer(0.1).timeout
		if Game._round_active and not Game.play_locked() and _me() != null:
			break
	for b in Game.players():
		if b.is_bot:
			b.set_physics_process(false)
	await _pause()
	await _dead()
	finish()


func _me() -> Player:
	return Game.player_for_peer(multiplayer.get_unique_id())


func _picker() -> void:
	print("-- class picker")
	var cs: ClassSelect = main.class_select
	_ok(cs.is_open() and hud.visible and hud.visibility_layer == 0, "the first class pick: no HUD behind it")
	_ok(cs._sub.text.begins_with(tr("CHOOSE CLASS  ·  %d").get_slice("%", 0)) and not cs._title.visible, "one line with the count (%s)" % cs._sub.text)
	cs.close_silently()
	_ok(hud.visibility_layer == 1, "picked: the HUD is there")


func _pause() -> void:
	print("-- pause")
	var pause = main.get_node("CanvasLayer/Pause")
	pause.open()
	_ok(get_tree().paused and hud.visibility_layer == 0, "paused, the tree stopped: the HUD is not drawn")
	_ok(pause._resume_key.text == Game.prompt_key("toggle_mouse") and pause._resume_key.text != "", "Resume shows its key (%s)" % pause._resume_key.text)
	pause.close()
	_ok(hud.visibility_layer == 1, "resumed: it is back")
	Game.mode = Game.MODE_TDM
	Game.team_kills = [4, 9]
	var team := _me().team_id
	for t in 2:
		_me().team_id = t
		pause.refresh_score()
		_ok(_texts(pause._score_left).has(str(Game.team_kills[t])), "team %d: your own score is on the left" % t)
	_me().team_id = team
	Game.team_kills = [0, 0]
	Game.mode = Game.MODE_FFA
	await get_tree().process_frame


func _dead() -> void:
	print("-- dead")
	var me := _me()
	var alive := await _score_something(100, 700)
	_ok(alive.drawn == 3 and alive.sounds == 2 and alive.trick_sound, "alive: the word, the popup and the meter are drawn, with their sounds %s" % alive)
	hud._hide_trick()
	await get_tree().create_timer(ComboMeter.SFX_GAP * 2.0).timeout # two dings closer than that are one, dead or alive
	Game.send_death_report(-1, me.peer_id, &"rifle")
	PawnVitals.die(me)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(hud.overlay.dead and hud.death.line.text == tr("RESPAWN IN %d") % 2, "no crosshair, and the line counts down (%s)" % hud.death.line.text)
	var dead := await _score_something(100, 700)
	_ok(dead.drawn == 0, "dead: none of the three is drawn %s" % dead)
	_ok(dead.sounds == alive.sounds and dead.trick_sound, "but they sound the same")
	_ok(dead.style == alive.style and dead.tricks == alive.tricks and dead.style > 0, "the score counts the same (+%d)" % dead.style)
	_ok(dead.saved == alive.saved and dead.saved.style > 0, "and the career file gets the same %s" % dead.saved)
	hud._news_up = true
	hud._refresh_standing()
	_ok(not hud.quiet.popup_seen(), "a flag row does not wait for a popup nobody sees")
	_card_and_line()
	for i in 60:
		await get_tree().create_timer(0.1).timeout
		if not me.is_dead:
			break
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(not hud.overlay.dead and hud.quiet.dead_nodes().all(func(n: CanvasItem) -> bool: return n.visibility_layer == 1), "respawned: all of it is back")
	_ok(DeathScreen.line_text(1.2, true, "Bot 3") == tr("WATCHING %s") % "BOT 3", "Defuse: the line says who you watch")
	_ok(DeathScreen.line_text(1.2, true, "") == "", "Defuse with nobody to watch: no promise of a respawn")


## One trick kill and one landed combo by this pawn, as the server would send them, and what came of it.
func _score_something(points: int, banked: int) -> Dictionary:
	var id := _me().peer_id
	var style0 := int(Game.scores[id].style)
	var tricks0 := int((hud.board.stats.tricks.get(id, {"n": 0}) as Dictionary).n)
	var sounds0 := hud.combo_sfx_log.size()
	for k in SAVED:
		tracker.stats[k] = 0
	Tricks.apply(Game, id, -1, str(Style.pack(["airshot"])), points, 1.5, style0 + points, 0, false)
	Game._apply_combo([200, 2.0, 2.0, "WALLRUN", "build", 0])
	Game._apply_combo([200, 2.0, 0.0, "WALLRUN", "landed", banked])
	hud.show_radar_event("Bot", 1, false)
	var trick_sound := hud.trick.sfx.playing
	await get_tree().process_frame
	await get_tree().process_frame
	tracker.flush()
	var file := CareerStats.load_stats()
	var saved := {}
	for k in SAVED:
		saved[k] = int(file[k])
	return {
		"drawn": hud.quiet.dead_nodes().filter(func(n: CanvasItem) -> bool: return n.visible and n.visibility_layer != 0).size(),
		"style": int(Game.scores[id].style) - style0,
		"tricks": int(hud.board.stats.tricks[id].n) - tricks0,
		"sounds": hud.combo_sfx_log.size() - sounds0,
		"trick_sound": trick_sound,
		"saved": saved,
	}


func _card_and_line() -> void:
	for loc in ["en", "nl"]:
		TranslationServer.set_locale(loc)
		hud.show_death_report("A Very Long Player Name", 151, 40, 60, "revolver")
		var need := hud._death_report.get_combined_minimum_size()
		_ok(hud._death_report.offset_top + need.y <= DeathScreen.LINE_TOP, "%s: the card stays above the line (%s)" % [loc, need])
		_ok(_texts(hud._death_report).has(tr("GAVE %d, %d HP LEFT") % [40, 60]), "%s: %s" % [loc, " | ".join(_texts(hud._death_report))])
	TranslationServer.set_locale("en")


func _texts(n: Node) -> PackedStringArray:
	var out: PackedStringArray = []
	for l in n.find_children("*", "Label", true, false):
		if (l as Label).text != "":
			out.append((l as Label).text)
	return out
