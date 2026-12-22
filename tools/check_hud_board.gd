extends "res://tools/_check_base.gd"
## HudBoard, TrickPopup and StandingLine (scripts/hud/, split out of hud.gd in #315): Tab, and
## nothing else, opens the board; leaving the match hides its round cards (the round end itself:
## check_end_screen); the board sorts on the mode's score; a trick shows its
## word with the combo and hides again; the FFA line names your place. Driven through the real HUD.
##   godot --headless res://tools/check_hud_board.tscn


func _ready() -> void:
	Game.mode = Game.MODE_FFA
	Game.scores.clear()
	Game.scores[1] = {"name": "Me", "kills": 7, "team": 0, "style": 90, "deaths": 2}
	Game.scores[-1] = {"name": "Bot", "kills": 9, "team": 0, "style": 0, "deaths": 4}
	var hud: Hud = (load("res://scenes/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	hud.set_process(false)
	hud._local_peer_id = 1
	await get_tree().process_frame
	var b := hud.board

	var rows := Game.get_scores()
	rows.sort_custom(HudBoard.sort_scores)
	_ok(str(rows[0].name) == "Bot", "FFA kills: the leader sorts first")

	b.tick(0.016, true)
	_ok(b.open and hud.scoreboard_container.visible, "Tab opens the board")
	b.tick(0.016, false)
	_ok(not b.open and not hud.scoreboard_container.visible, "letting go of Tab closes it")

	hud._on_round_ended(1, "Me", {})
	_ok(hud.style_king_text().contains("ME"), "after a round: the style king names the style leader")
	b.tick(0.016, true)
	hud.reset_session()
	_ok(not b.open and hud.style_king_text() == "", "leaving the match closes the board and drops the round cards")

	hud.show_trick("AIRSHOT", 150, 1.5)
	_ok(hud.trick_text() == "AIRSHOT!" and hud.trick.sub.text.contains("x1.5 COMBO"), "a trick shows its word and combo")
	hud._hide_trick()
	_ok(hud.trick_text() == "", "and hides again")

	hud._local_peer_id = 1 # reset_session dropped it
	hud._standing.refresh(1)
	var st := hud._standing
	_ok(st.text.begins_with("2nd"), "FFA: the line names your place (%s)" % st.text)
	hud._standing.refresh(1, true)
	_ok(st.text == "", "nothing while the round counts down")
	_team_score(hud)
	_ok(StandingLine.ordinal(11) == "11th" and StandingLine.ordinal(22) == "22nd", "ordinals: 11th, 22nd")

	hud.queue_free()
	Game.scores.clear()
	Game.mode = Game.MODE_TDM
	print("HUD BOARD CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)


## #596 F5: every team mode shows the score, your own team on the left whichever team that is.
func _team_score(hud: Hud) -> void:
	for m in [Game.MODE_TDM, Game.MODE_STYLE_TDM]:
		Game.mode = m
		for id in Game.scores:
			Game.scores[id].team = 1 if id == 1 else 0
			Game.scores[id].merge({"kills": 9 if id == 1 else 4, "style": 9 if id == 1 else 4}, true)
		Game.team_kills = [4, 9]
		var others := Game.scores.size() - 1
		hud._standing.refresh(1)
		var mine := maxi(Game.local_team(), 0)
		_ok(hud._standing.text == "%d – %d" % [Game.team_score(mine), Game.team_score(1 - mine)] and others > 0,
			"%s: own score left, theirs right (%s)" % [Game.mode_name(), hud._standing.text])
	Game.mode = Game.MODE_FFA
