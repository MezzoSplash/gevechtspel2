extends Node
## #485 home-shots via main.tscn (de 3D-map staat erachter).
##   SHOT_SIZE=800|720   SHOT_FOCUS=<knopnaam> om de focus daar te zetten   SHOT_OUT=/path.png
##   xvfb-run godot --path . --resolution 1280x800 res://tools/shot_home_rows.tscn

func _ready() -> void:
	var sy := int(OS.get_environment("SHOT_SIZE")) if OS.get_environment("SHOT_SIZE") != "" else 800
	get_window().size = Vector2i(1280, sy)
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.6).timeout
	var want := OS.get_environment("SHOT_FOCUS")
	if want != "":
		var home := main.get_node("CanvasLayer/Menu/Center/Home")
		var b := home.find_child(want, true, false) as Button
		if b:
			b.grab_focus()
		await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"))
	get_tree().quit()