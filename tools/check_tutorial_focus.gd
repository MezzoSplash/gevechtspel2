extends Node
## #498: na START/NOT NOW op de NEW HERE-kaart moet de focus op een zichtbare knop staan, zodat een
## controller niet vastzit. Drukt NOT NOW via een echte ui_accept (de pad), toetst dat de focus op een
## zichtbare knop staat en dat ↓ daarna iets doet. Rood op main: de focus blijft op de verborgen knop.
## Zet Tutorial.seen() aan het eind terug, zodat de probe user://tutorial.cfg niet verandert.

var fail := 0
var _main: Node


func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	await get_tree().process_frame
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().create_timer(1.4).timeout
	var menu := _main.get_node("CanvasLayer/Menu")
	Tutorial.reset_seen()
	var card := menu.get_node_or_null("TutorialOffer")
	if card != null and not (card as Control).visible:
		await get_tree().create_timer(0.2).timeout
	_ok(card != null and (card as Control).visible, "de NEW HERE-kaart staat open")
	if card == null:
		_finish()
		return

	# Zet de focus op NOT NOW en druk met ui_accept (wat een pad doet).
	var later: Button = null
	for b in card.find_children("*", "Button", true, false):
		if (b as Button).text == "NOT NOW":
			later = b as Button
	_ok(later != null, "NOT NOW bestaat")
	if later:
		later.grab_focus()
		await get_tree().process_frame
		await _press(&"ui_accept")
		await get_tree().create_timer(0.2).timeout
		_ok(not (card as Control).visible, "de kaart is verborgen")
		var fo := get_viewport().gui_get_focus_owner()
		_ok(fo != null and fo.is_visible_in_tree(),
			"de focus staat op een zichtbare knop (#498)")
		if fo:
			await _press(&"ui_down")
			var after := get_viewport().gui_get_focus_owner()
			_ok(after != null and after != fo, "↓ doet daarna iets (focus %s → %s)" %
				[fo.name if fo else "niets", after.name if after else "niets"])
	_finish()


func _press(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	var u := InputEventAction.new()
	u.action = action
	u.pressed = false
	Input.parse_input_event(u)
	await get_tree().process_frame


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)


func _finish() -> void:
	Tutorial.reset_seen() # de probe laat user://tutorial.cfg zoals hij hem vond
	print("TUTORIAL FOCUS CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)