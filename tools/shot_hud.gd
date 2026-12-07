extends Node
## #483 HUD-shots: SHOT_SIZE=800|720, SHOT_HP=<n> om low HP te tonen.
##   SHOT_MODE=home|solo|hud  SHOT_OUT=/path.png
##   xvfb-run godot --path . res://tools/shot_design_now.tscn

func _ready() -> void:
	var sy := int(OS.get_environment("SHOT_SIZE")) if OS.get_environment("SHOT_SIZE") != "" else 800
	get_window().size = Vector2i(1280, sy)
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.4).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	var mode := OS.get_environment("SHOT_MODE")
	if mode == "hud":
		Game.bot_count = 4
		menu.set_match_choice(&"quay", Game.MODE_FFA)
		menu.play_local_pressed.emit()
		# Wait for the round to be live and the HUD to have settled.
		for _i in 300:
			await get_tree().create_timer(0.05).timeout
			if not Game.round_frozen and not Game.pause_open:
				break
		await get_tree().create_timer(2.5).timeout
		var hp_env := OS.get_environment("SHOT_HP")
		if hp_env != "":
			var hud = main.get_node("CanvasLayer/Hud")
			var pl = hud.get("_player")
			if pl == null:
				for p in main.get_tree().get_nodes_in_group("players"):
					if p != null and p.is_local():
						pl = p
						break
			if pl != null:
				pl.hp = float(hp_env)
			hud._on_health(float(hp_env), 100.0)
			print("dbg hp=", hud.vitals.hp, " anchor=", hud.hp_fill.anchor_right, " pl=", pl)
	else:
		if mode == "solo":
			menu.show_screen("solo")
			await get_tree().create_timer(0.6).timeout
		await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"))
	get_tree().quit()
