extends Node
## #480 mode-shots op het Singleplayer-scherm via main.tscn (de map blijft erachter).
##   SHOT_SIZE=800|720   SHOT_FOCUS=<chip-tekst, bv. GUN GAME>   SHOT_OUT=/path.png
##   xvfb-run godot --path . --resolution 1280x800 res://tools/shot_mode_groups.tscn

func _ready() -> void:
	var sy := int(OS.get_environment("SHOT_SIZE")) if OS.get_environment("SHOT_SIZE") != "" else 800
	get_window().size = Vector2i(1280, sy)
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.4).timeout
	var menu := main.get_node("CanvasLayer/Menu")
	menu.show_screen("solo")
	await get_tree().create_timer(0.6).timeout
	var want := OS.get_environment("SHOT_FOCUS")
	if want != "":
		var mode: ChoiceRow = menu._mode_opts.front()
		var groups := mode.get_node_or_null("Groups")
		if groups:
			for row in groups.get_children():
				for c in row.get_children():
					if c is Button and (c as Button).text == want:
						(c as Button).grab_focus()
		await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"))
	get_tree().quit()