extends Node
## Settings -> Controls, scrolled to the bottom of the list, at 1280x800 (#479): the row Reload has to
## sit completely above Back with air in between.

func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	# The real thing: main.tscn carries the 1920x1080 canvas, and that is where an 800 px window puts
	# Back on top of the list. A bare menu.tscn lays out in the window itself and hides the bug.
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(0.6).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.show_screen("settings")
	var panel := menu.get_node("Center/Settings/SettingsPanel") as ScrollContainer
	if panel.has_method("show_tab"):
		panel.call("show_tab", 2) # Controls
	await get_tree().create_timer(0.6).timeout
	panel.scroll_vertical = 1 << 20 # to the bottom
	await get_tree().create_timer(0.5).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"), " ", img.get_size())
	get_tree().quit()
