extends "res://tools/_check_base.gd"
## #595: the end of a round through a real match (main.tscn, FFA with bots). From the last kill to the next
## freeze the scoreboard never opens by itself, and Tab opens it in every phase (Esc the pause menu): before and after the final
## killcam, in the intermission, and while dead in the next round. The result stays all that time, makes
## room for the open board, and its count reaches zero when the round starts. The HUD that is about playing
## on is not drawn meanwhile and comes back after. Then the words per mode, and what a pad reads.
##   godot --headless --path . res://tools/check_end_screen.tscn

const SPEED := 5.0

var main: Node
var hud: Hud
var holding := false
var opened_alone := false # the board was open while nobody held Tab


func _ready() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().create_timer(0.6).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.last_bots = 3
	Game.bot_count = 3
	menu.set_match_choice(&"quay", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	hud = main.get_node("CanvasLayer/Hud")
	Engine.time_scale = SPEED
	if not await _until(func() -> bool: return Game._round_active and not Game.play_locked() and _me() != null, 60.0):
		_ok(false, "no round started")
		finish()
		return
	if main.class_select != null and main.class_select.is_open():
		main.class_select.close_silently()
	await _whole_end()
	Engine.time_scale = 1.0
	_words()
	_pad()
	finish()


func _process(_delta: float) -> void:
	if hud != null and hud.board != null and hud.board.open and not holding:
		opened_alone = true


func _me() -> Player:
	return Game.player_for_peer(multiplayer.get_unique_id())


## Waits in game seconds. False when it did not happen.
func _until(cond: Callable, seconds: float) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return false


func _whole_end() -> void:
	print("-- a real round end")
	var victim := 0
	for n in get_tree().get_nodes_in_group("player"):
		if (n as Player).peer_id != _me().peer_id:
			victim = (n as Player).peer_id
	Game.final_kill = {"k": _me().peer_id, "v": victim, "kt": 0, "vt": 1, "kn": "CHECK", "vn": "BOT", "w": "rifle", "hs": false}
	Game.scores[_me().peer_id]["kills"] = 19
	hud.board.stats.note_trick(hud._local_peer_id, "AIRSHOT", 300)
	Game._round_timer = Game.round_time - 0.01 # the clock runs out
	_ok(await _until(func() -> bool: return Game.killcam_active, 2.0), "the last kill locks the match for the replay")
	await _phase("before the replay", false)
	_ok(await _until(func() -> bool: return not Game.killcam_active, 30.0), "the replay ends")
	_ok(absf(hud.end_screen.left - Game.ROUND_END_TIME - Game.INTERMISSION_TIME) < 0.5, "the count starts after the replay (%.1f s)" % hud.end_screen.left)
	await _phase("after the final killcam", true)
	_ok(await _until(func() -> bool: return main._match_state == main.MatchState.INTERMISSION, 20.0), "the intermission starts")
	await _phase("intermission", true)
	_ok(hud.end_screen.best.text.contains("+300"), "one line about you: your best trick (%s)" % hud.end_screen.best.text)
	var last := 99.0
	while not Game.round_frozen and last > 0.0:
		last = hud.end_screen.left
		await get_tree().process_frame
	_ok(await _until(func() -> bool: return Game.round_frozen, 2.0) and last < 1.0, "the next round freezes when the count is at zero (%.2f s)" % last)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(not hud.end_screen.card.visible and not hud.end_screen.foot.visible, "and the result is gone")
	_ok(hud.quiet.round_end_nodes().all(func(n: CanvasItem) -> bool: return n.visibility_layer == 1), "the HUD is back")
	_ok(hud.style_king_text() == "" and not hud.board.round_card.visible, "the board has no cards of the last round")
	await _until(func() -> bool: return not Game.round_frozen, 10.0)
	PawnVitals.die(_me())
	_ok(await _until(func() -> bool: return hud.death_layer.visible, 3.0), "you die in the next round")
	await _tab("dead", false)
	_ok(not opened_alone, "in all that time the board was never open without Tab")


## The result is up, and Tab swaps it for the board and back. Esc opens the pause menu over it.
func _phase(what: String, count: bool) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var e := hud.end_screen
	_ok(e.card.is_visible_in_tree() and not hud.board.open, "%s: the result is up, the board is closed" % what)
	_ok(e.foot.visible == count, "%s: %s" % [what, "the count runs (%s)" % e.foot.text if count else "no count yet"])
	_ok(hud.quiet.round_end_nodes().size() >= 13 and hud.quiet.round_end_nodes().all(func(n: CanvasItem) -> bool: return n.visibility_layer == 0), "%s: nothing about playing on is drawn (%d pieces)" % [what, hud.quiet.round_end_nodes().size()])
	await _tab(what, true)
	await _pause(what)


## Esc opens the pause menu over the result, Esc again closes it, and the match goes on from there.
func _pause(what: String) -> void:
	var menu: Control = main.pause_ui
	await _esc()
	_ok(menu.is_visible_in_tree() and menu.buttons.is_visible_in_tree() and Game.pause_open, "%s: Esc opens the pause menu" % what)
	_ok(menu.get_parent() == hud.get_parent() and menu.get_index() > hud.get_index(), "%s: and it lies over the result" % what)
	await _esc()
	_ok(not menu.visible and not Game.pause_open and not get_tree().paused, "%s: Esc again closes it" % what)
	_ok(hud.end_screen.card.visible, "%s: and the result is still up" % what)


func _esc() -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_ESCAPE
		ev.physical_keycode = KEY_ESCAPE
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame


func _tab(what: String, result: bool) -> void:
	for pad in [false, true]:
		var how := "Back on the pad" if pad else "Tab"
		holding = true
		_hold(pad, true)
		await get_tree().process_frame
		await get_tree().process_frame
		_ok(hud.board.open and hud.scoreboard_container.is_visible_in_tree() and not hud.end_screen.card.visible, "%s: %s opens the board" % [what, how])
		if result:
			_ok(hud.style_king_text() != "" and hud.board.style_king.visible, "%s: the style king and the awards are on it" % what)
		_hold(pad, false)
		await get_tree().process_frame
		await get_tree().process_frame
		_ok(not hud.board.open and hud.end_screen.card.visible == result, "%s: letting go closes it" % what)
		holding = false


func _hold(pad: bool, down: bool) -> void:
	if pad:
		if down:
			Input.action_press("scoreboard")
		else:
			Input.action_release("scoreboard")
		return
	var ev := InputEventKey.new()
	ev.keycode = KEY_TAB
	ev.physical_keycode = KEY_TAB
	ev.pressed = down
	Input.parse_input_event(ev)


func _words() -> void:
	print("-- the words")
	hud.set_process(false)
	TranslationServer.set_locale("en")
	Game.scores = {1: {"name": "Me", "kills": 9, "team": 0, "style": 90, "deaths": 2}, 7: {"name": "Snommel", "kills": 14, "team": 1, "style": 40, "deaths": 4}}
	var e := hud.end_screen
	Game.mode = Game.MODE_FFA
	e.show_result(7, "Snommel", 1, {})
	_ok(e.title.text == "SNOMMEL WINS" and _score() == "14 KILLS  ·  YOU #2 WITH 9", "FFA lost: %s / %s" % [e.title.text, _score()])
	_ok(not e.best.visible, "no trick this round: no line about you")
	e.show_result(1, "Me", 1, {"pts": 120, "tags": "AIRSHOT"})
	_ok(e.title.text == "YOU WIN" and _score() == "9 KILLS" and e.best.text == "YOUR BEST TRICK  ·  AIRSHOT  ·  +120", "FFA won: %s / %s / %s" % [e.title.text, _score(), e.best.text])
	e.show_result(0, "", 1, {})
	_ok(e.title.text == "NO WINNER", "nobody won: %s" % e.title.text)
	Game.mode = Game.MODE_TDM
	Game.team_kills = [31, 28]
	e.show_result(0, "BLUE", 1, {})
	_ok(e.title.text == "YOUR TEAM WINS" and _score() == "31–28", "TDM won: %s / %s" % [e.title.text, _score()])
	Game.mode = Game.MODE_CTF
	Game.ctf_caps = [1, 3]
	e.show_result(1, "ORANGE", 1, {})
	_ok(e.title.text == "ORANGE WINS" and _score() == "1–3", "CTF lost: %s / %s" % [e.title.text, _score()])
	TranslationServer.set_locale("nl")
	e.show_result(1, "ORANGE", 1, {})
	e.tick(0.0, false)
	_ok(e.title.text == "ORANJE WINT" and e.foot.text == "VOLGENDE RONDE OVER 15  ·  TAB: SCORES", "Dutch: %s / %s" % [e.title.text, e.foot.text])
	TranslationServer.set_locale("en")
	e.clear()
	e.intermission()
	e.tick(0.0, false)
	_ok(e.foot.visible and not e.card.visible, "someone who joins in the intermission sees the count, and no result they missed")


func _score() -> String:
	return "".join(hud.end_screen.score_row.get_children().map(func(l: Label) -> String: return l.text))


func _pad() -> void:
	PadInput.active = true
	_ok(EndScreen.scores_key() == PadInput.pad_text("scoreboard") and EndScreen.scores_key() != "TAB", "on a pad the line names its button (%s)" % EndScreen.scores_key())
	PadInput.active = false
	_ok(EndScreen.scores_key() == "TAB", "on the keyboard: TAB")
