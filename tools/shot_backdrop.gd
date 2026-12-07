extends Node
## The menu's 3D backdrop without the menu on top, 1280x800 — the canvas the design sits on.

func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.6).timeout
	var menu := main.get_node("CanvasLayer/Menu") as CanvasItem
	menu.visible = false
	var hud := main.get_node_or_null("CanvasLayer/Hud") as CanvasItem
	if hud:
		hud.visible = false
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"))
	get_tree().quit()
