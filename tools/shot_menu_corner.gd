extends Node
## Menu, top-right corner at 1280x800 (#481): the version line as a player sees it.

func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.4).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"))
	get_tree().quit()
