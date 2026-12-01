extends Node
## #324 RoundStats and the round-end cards: moves count only when the combo gains points (the surf
## freeze toggles resend the same points), a land or bail starts a new combo, the longest one wins,
## top speed keeps the maximum, trick kills give the lobby awards with stable ties, and the HUD
## shows the own card and the awards at the round end, hides them with the other cards and starts
## clean when the next round's freeze begins. Driven through the real HUD feeds.
##   godot --headless res://tools/check_round_stats.tscn
var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	_pure()
	await _through_hud()
	print("ROUND STATS CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _pure() -> void:
	var s := RoundStats.new()
	s.note_combo(60, "WALLRUN", "build")
	s.note_combo(60, "WALLRUN", "frozen") # surf freeze toggle: same points, not a move
	s.note_combo(130, "WALLRUN > SURF", "frozen") # a move while surfing: new points
	s.note_combo(190, "WALLRUN > SURF > DIVE", "build")
	_ok(s.longest_combo == 3, "three moves, the freeze toggle is no move (%d)" % s.longest_combo)
	s.note_combo(0, "", "landed")
	s.note_combo(60, "WALLRUN", "build")
	s.note_combo(90, "WALLRUN > SLIDE", "build")
	_ok(s.longest_combo == 3 and s.longest_label == "WALLRUN > SURF > DIVE", "a shorter combo after a land keeps the longest")
	_ok(int(s.move_counts.get("WALLRUN", 0)) == 2 and int(s.move_counts.get("SURF", 0)) == 1, "moves are counted by name")
	_ok(s.top_moves(2) == PackedStringArray(["2 WALLRUN", "1 DIVE"]), "top moves: most first, ties by name (%s)" % ", ".join(s.top_moves(2)))
	s.note_combo(0, "", "bailed")
	s.note_combo(60, "DIVE", "build")
	_ok(s.longest_combo == 3, "a bail starts a new combo too")

	s.note_speed(12.0)
	s.note_speed(27.5)
	s.note_speed(3.0)
	_ok(is_equal_approx(s.top_speed, 27.5), "top speed keeps the maximum")

	s.note_trick(-2, "AIRSHOT", 150)
	s.note_trick(1, "GRAPPLE KILL + COMBO", 840)
	s.note_trick(1, "HOSE", 90)
	s.note_trick(-3, "LOS LONG", 840) # same payout, higher peer id: loses the tie
	var names := {1: "Me", -2: "Bot A", -3: "Bot B"}
	var aw := s.awards(names)
	_ok(aw.size() == 2, "two awards with two trick kills on one player")
	_ok(aw.size() > 0 and str(aw[0].title) == "BEST TRICK" and int(aw[0].peer) == -3 and str(aw[0].value) == "+840 LOS LONG",
		"best trick: the highest payout, ties to the lower peer id")
	_ok(aw.size() > 1 and str(aw[1].title) == "MOST TRICK KILLS" and int(aw[1].peer) == 1 and str(aw[1].value) == "2",
		"most trick kills")
	_ok(s.awards({1: "Me"}).size() == 2 and int(s.awards({1: "Me"})[0].peer) == 1, "players who left are skipped")
	s.reset()
	_ok(s.longest_combo == 0 and s.top_speed == 0.0 and s.tricks.is_empty() and s.move_counts.is_empty(), "reset clears everything")
	_ok(s.awards(names).is_empty(), "no trick kills, no awards")


func _through_hud() -> void:
	Game.mode = Game.MODE_FFA
	Game.scores.clear()
	Game.scores[1] = {"name": "Me", "kills": 3, "team": 0, "style": 900, "deaths": 1}
	Game.scores[-1] = {"name": "Bot", "kills": 2, "team": 0, "style": 150, "deaths": 2}
	var hud: Hud = (load("res://scenes/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	hud.set_process(false)
	hud._local_peer_id = 1
	await get_tree().process_frame
	var b := hud.board

	hud._on_round_freeze(true)
	hud._on_combo_changed(60, 1.0, Combo.TIME, "WALLRUN", "build", 0)
	hud._on_combo_changed(120, 1.5, Combo.TIME, "WALLRUN > DIVE", "build", 0)
	hud._on_combo_changed(0, 1.0, 0.0, "", "landed", 120)
	b.stats.note_speed(21.4) # the speed meter needs a pawn; its feed is one line in _tick_speed_meter
	hud._on_trick_scored(1, Style.pack([Style.AIRSHOT]), 300, 1.0, 300)
	hud._on_trick_scored(1, Style.pack([Style.AIRSHOT]), 120, 1.0, 420)
	hud._on_trick_scored(-1, "", 150, 1.0, 150)
	hud._on_round_ended(1, "Me", {})
	var own := b.round_card.text if b.round_card else ""
	_ok(b.round_card != null and b.round_card.visible, "round end shows the own card")
	_ok(own.contains("TOP SPEED 21.4") and own.contains("LONGEST COMBO 2 MOVES") and own.contains("BEST TRICK +300"),
		"own card: speed, combo and best trick (%s)" % own.replace("\n", " / "))
	var aw: String = b.style_king.text if b.style_king else ""
	_ok(aw.begins_with("STYLE KING") and aw.contains("BEST TRICK  ·  ME  ·  +300") and aw.contains("MOST TRICK KILLS  ·  ME  ·  2"),
		"one gold card: the style king with the awards under it (%s)" % aw.replace("\n", " / "))
	_ok(not own.contains("\n"), "the own round is one line, no move counts (playtest: too busy)")
	_ok(b.round_card.get_parent() == b.container and b.round_card.get_index() == b.style_king.get_index() + 1,
		"the own line sits right under the gold card")
	b.refresh()
	_ok(is_instance_valid(b.round_card) and is_instance_valid(b.style_king), "a board refresh keeps the cards")
	b.tick(HudBoard.ROUND_END_SHOW + 0.1, false)
	_ok(not b.round_card.visible and not b.style_king.visible, "they hide with the other round-end cards")
	hud._on_round_freeze(true)
	hud._on_round_ended(1, "Me", {})
	_ok(not b.round_card.visible, "the next round starts clean: no own line")

	hud.queue_free()
	Game.scores.clear()
	Game.mode = Game.MODE_TDM
