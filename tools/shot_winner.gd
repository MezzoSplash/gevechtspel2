extends Node
## The end of a round (#595): EndScreen as it comes up, and the scoreboard with its cards behind Tab. Every
## mode with its own score line, in both languages and two sizes, to /tmp/end/<name>_<lang>_<height>.png.
## Needs a display:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . res://tools/shot_winner.tscn

const OUT := "/tmp/end/"
const SAMPLE := [
	[1, "Gianni", 0, 14, 6, 320], [-1, "Bot 1", 0, 9, 8, 0], [-2, "Bot 2", 0, 5, 10, 0],
	[-3, "Bot 3", 0, 3, 7, 0], [7, "Snommel", 1, 18, 9, 150], [-4, "Bot 4", 1, 8, 9, 0],
	[-5, "Bot 5", 1, 6, 11, 40], [-6, "Bot 6", 1, 2, 12, 0],
]

var hud: Control


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.32, 0.38, 0.44)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	hud = (load("res://scenes/hud.tscn") as PackedScene).instantiate()
	layer.add_child(hud)
	hud.set_process(false)
	hud._local_peer_id = 1
	Game.kill_limit = 40
	Game.defuse = Defuse.fresh()
	Game.defuse.merge({"wins_a": 3, "wins_b": 2}, true)
	await get_tree().process_frame
	_sample_round()
	for locale in ["en", "nl"]:
		TranslationServer.set_locale(locale)
		for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
			get_window().size = size
			await _round("ffa_other", Game.MODE_FFA, 7, "Snommel")
			await _round("ffa_you", Game.MODE_FFA, 1, "Gianni")
			await _round("tdm", Game.MODE_TDM, 0, "BLUE")
			await _round("ctf", Game.MODE_CTF, 1, "ORANGE")
			await _round("defuse", Game.MODE_DEFUSE, 0, "BLUE")
			await _round("draw", Game.MODE_TDM, Game.TEAM_DRAW, "DRAW")
	get_tree().quit()


## #324: a round for the own card and the awards on the board.
func _sample_round() -> void:
	var st: RoundStats = hud.board.stats
	st.note_speed(24.6)
	for e in [[60, "WALLRUN"], [140, "WALLRUN > WALL JUMP"], [210, "WALLRUN > WALL JUMP > SURF"],
			[270, "WALLRUN > WALL JUMP > SURF > DIVE"], [330, "WALL JUMP > SURF > DIVE > GRAPPLE"]]:
		st.note_combo(e[0], e[1], "build")
	st.note_combo(0, "", "landed")
	for t in [[1, "GRAPPLE KILL + COMBO", 840], [1, "AIRSHOT", 150], [7, "LOS LONG", 610], [7, "HOSE", 90], [7, "AIRSHOT", 200]]:
		st.note_trick(t[0], t[1], t[2])


func _round(what: String, mode: int, winner: int, winner_name: String) -> void:
	Game.mode = mode
	Game.scores.clear()
	for r in SAMPLE:
		if mode == Game.MODE_FFA and winner == 1 and int(r[0]) == 7:
			continue # so that you really are first
		Game.scores[r[0]] = {"name": r[1], "kills": r[3], "team": r[2], "style": r[5], "deaths": r[4]}
		Game.pings[r[0]] = 24 if r[0] > 0 else -1
	Game.team_kills = [31, 31] if winner == Game.TEAM_DRAW else [31, 28]
	Game.ctf_caps = [2, 3]
	hud._on_round_ended(winner, winner_name, {})
	hud.show_death_report("Bot 12", 151, 3, 0, 0, 100, "revolver") # the playtest screen had one
	hud.death_layer.visible = true
	await _save(what)
	if hud.get("end_screen") != null and what in ["ffa_other", "tdm"]:
		Input.action_press("scoreboard")
		await _save(what + "_tab")
		Input.action_release("scoreboard")
		hud._process(0.016)


func _save(what: String) -> void:
	hud._process(0.016)
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s%s_%s_%d.png" % [OUT, what, TranslationServer.get_locale(), get_window().size.y])
