extends Node
## #479: een Settings-tab op een gekozen maat, helemaal naar beneden gescrold, met de map erachter.
##   SHOT_SIZE=1280x720|1280x800|1920x1080   SHOT_TAB=0..5 (Game..Access)   SHOT_OUT=/pad.png
##   xvfb-run -a ~/.local/bin/godot --path . --resolution 1280x800 res://tools/shot_settings_back.tscn
## Print ook de lucht tussen de lijst en Back, zodat het beeld en de meting naast elkaar te leggen zijn.

func _ready() -> void:
	var s := String(OS.get_environment("SHOT_SIZE")).split("x")
	get_window().size = Vector2i(int(s[0]), int(s[1]))
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(0.8).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.show_screen("settings")
	var panel := menu.get_node("Center/Settings/SettingsPanel") as ScrollContainer
	panel.show_tab(int(OS.get_environment("SHOT_TAB")))
	await get_tree().create_timer(0.6).timeout
	panel.scroll_vertical = 1 << 20
	await get_tree().create_timer(0.6).timeout
	await get_tree().process_frame
	var back := menu.get_node("Center/Settings/BackButton") as Control
	print("AIR %.1f px tussen lijst (%.0f) en Back (%.0f)" % [
		back.global_position.y - panel.get_global_rect().end.y,
		panel.get_global_rect().end.y, back.global_position.y])
	var img := get_viewport().get_texture().get_image()
	img.save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"), " ", img.get_size())
	get_tree().quit()
