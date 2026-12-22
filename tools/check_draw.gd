extends "res://tools/_check_base.gd"
## #588: a team round that is level when the clock runs out is a draw, 0-0 too, in every team mode with a
## clock (TDM, Style TDM, CTF). A lead of one still wins for either team, and FFA, Gun Game and the kill
## limit stay as they were. Drives the real clock (Game.update_round_timer) with a real HUD on the signal, so
## the winner card is checked as well. Over a real connection: tools/net_draw.sh.

const DRAW := -1 # the number on the wire, on purpose not Game.TEAM_DRAW

var ended: Array = []
var hud: Control


func _ready() -> void:
	hud = (load("res://scenes/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	hud.set_process(false)
	hud._local_peer_id = 1
	await get_tree().process_frame
	Game.round_ended.connect(func(w: int, n: String, _s: Dictionary) -> void: ended.append([w, n]))
	for mode in [Game.MODE_TDM, Game.MODE_STYLE_TDM, Game.MODE_CTF]:
		var word := str(Game.MODE_NAMES[mode])
		_time_up(mode, 0, 0)
		_draw_card("%s 0-0" % word)
		_time_up(mode, 3, 3)
		_draw_card("%s 3-3" % word)
		_time_up(mode, 4, 3)
		_team_card("%s 4-3" % word, Game.TEAM_A)
		_time_up(mode, 3, 4)
		_team_card("%s 3-4" % word, Game.TEAM_B)
	_others()
	_dutch()
	finish()


## One round of `mode` with this score for blue and orange, whose clock runs out.
func _time_up(mode: int, a: int, b: int) -> void:
	_score(mode, a, b)
	Game._round_active = true
	Game._round_timer = Game.round_time - 0.01
	_ok(not Game.update_round_timer(0.0) and ended.is_empty(), "the round runs until the clock is empty")
	_ok(Game.update_round_timer(0.02) and ended.size() == 1 and not Game._round_active, "time up ends it once")


func _score(mode: int, a: int, b: int) -> void:
	ended.clear()
	Game.mode = mode
	Game.scores.clear()
	Game.scores[1] = {"name": "Me", "kills": 1, "team": Game.TEAM_A, "style": a if mode == Game.MODE_STYLE_TDM else 0, "deaths": 1}
	Game.scores[7] = {"name": "Them", "kills": 1, "team": Game.TEAM_B, "style": b if mode == Game.MODE_STYLE_TDM else 0, "deaths": 1}
	# The two counters that do not count in this mode say the opposite, so a rule that reads the wrong one shows.
	Game.team_kills = [a, b] if mode == Game.MODE_TDM else [b + 5, a]
	Game.ctf_caps = [a, b] if mode == Game.MODE_CTF else [b + 5, a]


func _draw_card(what: String) -> void:
	_ok(ended == [[DRAW, "DRAW"]], "%s: a draw (%s)" % [what, ended])
	_no_colour(what)
	hud._on_killcam_finished()
	_no_colour(what + ", after the killcam")


func _no_colour(what: String) -> void:
	var box := _box()
	_ok(_text("Kicker") == tr("ROUND OVER") and _text("Name") == tr("DRAW"), "%s: the card says so (%s / %s)" % [what, _text("Kicker"), _text("Name")])
	_ok(box.seam_side == CrystalStyle.Side.NONE and box.seam_color.a == 0.0, "%s: no team colour on the card" % what)


func _team_card(what: String, team: int) -> void:
	_ok(ended == [[team, Game.TEAM_NAMES[team]]], "%s: %s wins (%s)" % [what, Game.TEAM_NAMES[team], ended])
	_ok(_text("Name") == Game.TEAM_NAMES[team] and _box().seam_color == Player.team_color(team), "%s: the card is %s" % [what, Game.TEAM_NAMES[team]])


func _box() -> CrystalStyle:
	return hud.board.winner.get_theme_stylebox("panel") as CrystalStyle


func _text(node: String) -> String:
	return (hud.board.winner.get_node("V/" + node) as Label).text


## What must not change: FFA has no draw (and its winner -1 is a bot), and a limit still gives a winner.
func _others() -> void:
	for mode in [Game.MODE_FFA, Game.MODE_GUN_GAME]:
		_score(mode, 0, 0)
		Game.scores = {-1: {"name": "Bot 1", "kills": 4, "team": Game.TEAM_B, "style": 0, "deaths": 0}}
		Game.gun_level = {-1: 3}
		Game._round_active = true
		Game._round_timer = Game.round_time
		Game.update_round_timer(0.01)
		_ok(ended == [[-1, "Bot 1"]] and _text("Name") == "BOT 1", "%s: bot -1 wins, that is no draw (%s, %s)" % [Game.MODE_NAMES[mode], ended, _text("Name")])
	_score(Game.MODE_TDM, Game.win_kills(), Game.win_kills())
	Game._round_active = true
	Game._check_win_team(Game.TEAM_B)
	_ok(ended == [[Game.TEAM_B, Game.TEAM_NAMES[Game.TEAM_B]]], "the kill limit still has a winner (%s)" % [ended])


func _dutch() -> void:
	var nl := load("res://i18n/nl.po") as Translation
	_ok(str(nl.get_message(&"DRAW")) == "GELIJKSPEL", "Dutch card: %s" % nl.get_message(&"DRAW"))
	_ok(str(nl.get_message(&"Round ended! It's a draw")) != "", "Dutch status line")
