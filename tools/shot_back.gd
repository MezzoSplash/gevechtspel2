extends Node
## Settings at 1280x800 (#484): the back button, and the version pill in the corner.

func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.4).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.show_screen("settings")
	await get_tree().create_timer(0.6).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"))
	get_tree().quit()
