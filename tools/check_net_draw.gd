extends "res://tools/_check_base.gd"
## #588, client half: what a real client hears and shows when the clock runs out on a level score. The
## server half (net_draw_server) plays 0-0, 3-3, 4-3 and 3-4. Run through tools/net_draw.sh.
const EXPECT := [[-1, "DRAW"], [-1, "DRAW"], [0, "BLUE"], [1, "ORANGE"]]

var heard: Array = []
var shown: Array = [] # per round end: the big line on the card, and whether it has a team colour
var status: Array = []


func _port(default_port: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			return int(a.substr(5))
	return default_port


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	Game.round_ended.connect(func(w: int, n: String, _s: Dictionary) -> void:
		heard.append([w, n])
		var card: PanelContainer = main.hud.end_screen.card
		shown.append([main.hud.end_screen.title.text, (card.get_theme_stylebox("panel") as CrystalStyle).seam_color.a > 0.0])
		status.append(menu.status_label.text))
	menu.set_host_ip("127.0.0.1")
	menu.set_host_port(_port(7797))
	menu.connect_pressed.emit()
	var path := OS.get_environment("DRAW_VIEW")
	for i in 400:
		await get_tree().create_timer(0.1).timeout
		if FileAccess.file_exists(path) and heard.size() >= EXPECT.size():
			break
	await get_tree().create_timer(0.3).timeout
	var server: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	_ok(server == JSON.parse_string(JSON.stringify(EXPECT)), "server: 0-0 and 3-3 draw, 4-3 blue, 3-4 orange (%s)" % JSON.stringify(server))
	_ok(JSON.stringify(heard) == JSON.stringify(EXPECT), "client heard the same (%s)" % JSON.stringify(heard))
	var blue := int(Game.scores.get(multiplayer.get_unique_id(), {}).get("team", -1)) == Game.TEAM_A
	_ok(shown == [[tr("DRAW"), false], [tr("DRAW"), false], ["YOUR TEAM WINS" if blue else "BLUE WINS", true], ["ORANGE WINS" if blue else "YOUR TEAM WINS", true]], "client shows it, a draw without a team colour (%s)" % [shown])
	_ok(status.size() == 4 and status[0] == tr("Round ended! It's a draw") and status[2] == tr("Round ended! %s wins") % "BLUE", "status line (%s)" % [status])
	print("NET DRAW CHECK %s" % ("OK" if fails == 0 else "FAILED"))
	finish()
