extends Node
## #498: na NOT NOW (of START) op de NEW HERE-kaart moet de focus op een zichtbare knop staan,
## zodat een controller niet vastzit. Op main blijft de focus op de verborgen knop en werkt ↓ niet.
## Zet Tutorial.seen() aan het eind terug, zodat de probe niets in user:// achterlaat.

var fail := 0
var _main: Node


func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	await get_tree().process_frame
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().create_timer(1.4).timeout
	var menu := _main.get_node("CanvasLayer/Menu")
	var card := menu.get_node_or_null("TutorialOffer")
	_ok(card != null and (card as Control).visible, "de NEW HERE-kaart staat open")
	if card == null:
		_finish()
		return

	# NOT NOW: zoek de knop en druk erop via zijn signaal (dat is wat een klik/pad doet).
	var later: Button = null
	for b in card.find_children("*", "Button", true, false):
		if (b as Button).text == "NOT NOW":
			later = b as Button
	_ok(later != null, "NOT NOW bestaat")
	if later:
		later.pressed.emit()
		await get_tree().create_timer(0.2).timeout
		_ok(not (card as Control).visible, "de kaart is verborgen")
		var fo := get_viewport().gui_get_focus_owner()
		_ok(fo != null and fo.is_visible_in_tree(), "de focus staat op een zichtbare knop (#498)")
		if fo:
			var e := InputEventAction.new()
			e.action = &"ui_down"
			e.pressed = true
			Input.parse_input_event(e)
			await get_tree().process_frame
			var after := get_viewport().gui_get_focus_owner()
			_ok(after != null and after != fo, "↓ doet daarna iets (focus %s → %s)" %
				[fo.name if fo else "niets", after.name if after else "niets"])
	_finish()


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)


func _finish() -> void:
	Tutorial.reset_seen() # de probe laat user://tutorial.cfg zoals hij hem vond
	print("TUTORIAL FOCUS CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)