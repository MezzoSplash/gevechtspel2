extends Node
## #135: het licentie- en creditscherm. Het hangt aan Settings > Game, leest LICENSES.txt (dus
## precies wat er in de build zit), toont sqorchtech als maker en gaat met BACK en Esc weer dicht.

var fail := 0


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.2).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	menu.show_screen("settings")
	var panel := menu.get_node("Center/Settings/SettingsPanel") as ScrollContainer
	panel.show_tab(0) # Game
	await get_tree().create_timer(0.5).timeout
	var btn := panel.find_child("LicensesButton", true, false) as Button
	_ok(btn != null, "knop Licenses and credits staat in Settings > Game")
	if btn == null:
		_finish()
		return
	btn.pressed.emit()
	for _i in 4:
		await get_tree().process_frame
	var layer := main.get_node("CanvasLayer")
	var view := layer.get_node_or_null("LicensesView") as Control
	_ok(view != null and view.is_visible_in_tree(), "het scherm opent bovenop het menu")
	if view == null:
		_finish()
		return
	var text := view.find_child("Text", true, false) as RichTextLabel
	_ok(text != null, "het scherm heeft een tekstvlak")
	if text:
		for needle in ["Godot Engine", "Permission is hereby granted", "discord-rich-presence-godot",
				"Piper", "Kenney", "sqorchtech", "11 December 2026"]:
			_ok(text.text.contains(needle), "de tekst noemt " + needle)
	var back := view.find_child("BackButton", true, false) as Button
	_ok(back != null, "het scherm heeft een BACK-knop")
	if back:
		_ok(back.has_focus(), "BACK heeft de focus bij openen")
		back.pressed.emit()
		for _i in 4:
			await get_tree().process_frame
		_ok(layer.get_node_or_null("LicensesView") == null, "BACK sluit het scherm")
	# En de Esc-route: het scherm sluit en de toets gaat niet door naar het menu.
	btn.pressed.emit()
	for _i in 3:
		await get_tree().process_frame
	var again := layer.get_node_or_null("LicensesView") as Control
	_ok(again != null, "het scherm opent opnieuw")
	if again != null:
		var ev := InputEventAction.new()
		ev.action = &"ui_cancel"
		ev.pressed = true
		get_viewport().push_input(ev)
		for _i in 4:
			await get_tree().process_frame
		_ok(layer.get_node_or_null("LicensesView") == null, "Esc sluit het scherm")
		_ok(menu.get_node("Center/Settings").visible, "en het menu erachter blijft staan")
	_finish()


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)


func _finish() -> void:
	print("CREDITS CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)
