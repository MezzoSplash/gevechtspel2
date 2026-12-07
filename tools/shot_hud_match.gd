extends Node
## #483 HUD-shots in een echte match, via main.tscn (de map staat erachter).
##   SHOT_SIZE=800|720   SHOT_HP=<n> om low HP te tonen   SHOT_OUT=/path.png
##   xvfb-run godot --path . --resolution 1280x800 res://tools/shot_hud_match.tscn
## (Het oude tools/shot_hud.gd blijft voor scoreboard, streaks en speed bij sprint/surf.)

var _main: Node


func _ready() -> void:
	var sy := int(OS.get_environment("SHOT_SIZE")) if OS.get_environment("SHOT_SIZE") != "" else 800
	get_window().size = Vector2i(1280, sy)
	await get_tree().process_frame
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().create_timer(1.4).timeout
	var menu = _main.get_node("CanvasLayer/Menu")
	Game.bot_count = 4
	menu.set_match_choice(&"quay", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	for _i in 300:
		await get_tree().create_timer(0.05).timeout
		if not Game.round_frozen and not Game.pause_open:
			break
	await get_tree().create_timer(2.5).timeout
	var hp_env := OS.get_environment("SHOT_HP")
	if hp_env != "":
		var hud = _main.get_node("CanvasLayer/Hud")
		var pl = hud.get("_player")
		if pl != null:
			pl.hp = float(hp_env)
		hud._on_health(float(hp_env), 100.0)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"))
	get_tree().quit()