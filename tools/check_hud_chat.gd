extends "res://tools/_check_base.gd"
## HudChat (scripts/hud/hud_chat.gd, split out of hud.gd): open/close drives Game.chat_open, player
## text cannot become BBCode, the log keeps the newest LOG_MAX lines at the bottom, who joined or
## left is a line in that log (#596), long lines never push it past LOG_HEIGHT, and a name takes the
## colour the HUD hands it.
##   godot --headless res://tools/check_hud_chat.tscn


func _ready() -> void:
	var log := VBoxContainer.new()
	var input := LineEdit.new()
	for n in [log, input]:
		add_child(n)
	var chat := HudChat.new(log, input, func(n: String, _t: int) -> Color:
		return Color.RED if n == "Red" else Color.WHITE)
	_ok(not input.visible, "the input starts hidden")
	chat.open()
	_ok(Game.chat_open and input.visible, "open: chat_open and the box shows")
	input.text = "half typed"
	chat.close(false)
	_ok(not Game.chat_open and not input.visible and input.text == "", "close: box hidden and emptied")

	_ok(HudChat.bb_escape("[img]x[/img]") == "[lb]img]x[lb]/img]", "player text cannot open a BBCode tag")
	chat.add_message("Red", 1, "[font_size=90]big")
	var row := log.get_child(0) as RichTextLabel
	_ok(row.text.begins_with("[color=#%s]Red[/color]" % Color.RED.lightened(StandingLine.TEAM_LIFT).to_html(false)), "the name takes the HUD's colour")
	_ok(row.get_parsed_text() == "Red  [font_size=90]big", "a tag in the message shows as text")
	for i in HudChat.LOG_MAX + 3:
		chat.add_message("P", 0, "line %d" % i)
	_ok(log.get_child_count() <= HudChat.LOG_MAX + 1, "the log is capped (%d rows, queued frees aside)" % log.get_child_count())
	var last := log.get_child(log.get_child_count() - 1) as RichTextLabel
	_ok(last.get_parsed_text().ends_with("line %d" % (HudChat.LOG_MAX + 2)), "the newest line is at the bottom")

	chat.add_presence("[b]Leaver", false, 1)
	last = log.get_child(log.get_child_count() - 1) as RichTextLabel
	_ok(last.get_parsed_text() == "[b]Leaver left", "who left is the newest line in the log (%s)" % last.get_parsed_text())
	chat.add_presence("Joiner", true, 0)
	_ok(log.get_child_count() == HudChat.LOG_MAX, "and counts toward the same cap (%d)" % log.get_child_count())
	log.size.x = 340.0
	for i in HudChat.LOG_MAX:
		chat.add_message("Long", 0, "a line that needs more than one row in this box, so it wraps, and wraps again %d" % i)
	for i in 4:
		await get_tree().process_frame
	_ok(log.get_combined_minimum_size().y <= HudChat.LOG_HEIGHT and log.get_child_count() > 1,
		"long lines make room for themselves (%.0f px, %d rows)" % [log.get_combined_minimum_size().y, log.get_child_count()])

	print("HUD CHAT CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)
