extends Node
## #135: screenshot van het licentie- en creditscherm, via het echte menu (Settings > Game).
##   SHOT_SIZE=1280x800   SHOT_OUT=/pad.png   SHOT_SCROLL=1 (naar de makercredits onderaan)
##   xvfb-run -a ~/.local/bin/godot --path . --resolution 1280x800 res://tools/shot_credits.tscn

func _ready() -> void:
	var s := String(OS.get_environment("SHOT_SIZE")).split("x")
	get_window().size = Vector2i(int(s[0]), int(s[1]))
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.show_screen("settings")
	var panel := menu.get_node("Center/Settings/SettingsPanel") as ScrollContainer
	panel.show_tab(0)
	await get_tree().create_timer(0.5).timeout
	var btn := panel.find_child("LicensesButton", true, false) as Button
	btn.pressed.emit()
	await get_tree().create_timer(0.5).timeout
	if OS.get_environment("SHOT_SCROLL") == "1":
		var view := main.get_node_or_null("CanvasLayer/LicensesView")
		var scroll := view.find_child("Scroll", true, false) as ScrollContainer if view else null
		if scroll:
			scroll.scroll_vertical = 1 << 20
		await get_tree().create_timer(0.4).timeout
	for _i in 3:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(String(OS.get_environment("SHOT_OUT")))
	print("saved ", OS.get_environment("SHOT_OUT"), " ", img.get_size())
	get_tree().quit()
