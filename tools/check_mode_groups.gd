extends Node
## #480: de modus-chips gegroepeerd per soort op het smalle paneel.
##   KILLS [TDM][FFA][GUN GAME] · STYLE [TEAM][FFA] · GOAL [CTF][DEFUSE]
## Toetst de rijen en labels, dat geen chip tekst afkapt, de hintregel (met de volledige naam en bij
## Style de streeptekst), de limietregel bij MATCH, en de navigatie met echte ui_*-acties.
## Op de oude code faalt dit: daar is één grid van zeven chips zonder labels.

var fail := 0
var _main: Node


func _ready() -> void:
	var h := int(OS.get_environment("CHECK_SIZE")) if OS.get_environment("CHECK_SIZE") != "" else 800
	get_window().size = Vector2i(1280, h)
	await get_tree().process_frame
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().create_timer(1.4).timeout
	var menu := _main.get_node("CanvasLayer/Menu")
	menu.show_screen("solo")
	await get_tree().create_timer(0.6).timeout
	await _measure(menu)
	print("MODE GROUPS CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)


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


func _measure(menu: Node) -> void:
	var mode: ChoiceRow = menu._mode_opts.front() if not menu._mode_opts.is_empty() else null
	_ok(mode != null, "ModeOption bestaat")
	if mode == null:
		return
	var groups := mode.get_node_or_null("Groups") as VBoxContainer
	_ok(groups != null, "ModeOption heeft een Groups-box (#480)")
	if groups == null:
		return

	# 1. drie rijen met de juiste labels en chips
	var want := [
		{"label": "KILLS", "chips": ["TDM", "FFA", "GUN GAME"]},
		{"label": "STYLE", "chips": ["TEAM", "FFA"]},
		{"label": "GOAL", "chips": ["CTF", "DEFUSE"]},
	]
	_ok(groups.get_child_count() == 3, "drie groepen (nu %d)" % groups.get_child_count())
	for gi in mini(groups.get_child_count(), 3):
		var row := groups.get_child(gi) as HBoxContainer
		var lab := row.get_child(0) as Label
		_ok(lab.text == want[gi]["label"], "label %d is %s (nu %s)" % [gi, want[gi]["label"], lab.text])
		_ok(lab.get_theme_font_size("font_size") >= 16, "label %s is minstens 16 px (nu %d)" % [lab.text, lab.get_theme_font_size("font_size")])
		var chips: Array[Button] = []
		for c in row.get_children():
			if c is Button:
				chips.append(c as Button)
		var texts: PackedStringArray = []
		for b in chips:
			texts.append(b.text)
		_ok(texts == PackedStringArray(want[gi]["chips"]),
			"groep %s heeft %s (nu %s)" % [want[gi]["label"], ", ".join(PackedStringArray(want[gi]["chips"])), ", ".join(texts)])
		# 2. geen afgekapte tekst: de tekst moet binnen de chip passen
		for b in chips:
			var f := b.get_theme_font("font")
			var size := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
			_ok(size <= b.size.x - 8.0, "chip %s past (%d px tekst in %d px)" % [b.text, int(size), int(b.size.x)])
			_ok(b.get_theme_font_size("font_size") >= 16, "chip %s is minstens 16 px" % b.text)
		# de rij blijft binnen het paneel
		var row_right := row.get_global_rect().end.x
		var panel_right := (menu.get_node("Center/Solo") as Control).get_global_rect().end.x
		_ok(row_right <= panel_right + 1.0, "rij %s past in het paneel (%.0f / %.0f)" % [lab.text, row_right, panel_right])

	# 3. de hintregel noemt de volledige naam; bij Style ook de streaks
	var hint := menu.get_node_or_null("Center/Solo/ModeHint") as Label
	_ok(hint != null, "hintregel bestaat")
	if hint:
		var full := Game.mode_name(mode.selected)
		_ok(hint.text.begins_with(full), "hint begint met de volledige naam %s (%s)" % [full, hint.text])
		_ok(hint.text.count(full) == 1, "de naam staat er één keer in, niet dubbel (%s)" % hint.text)
		mode.select(3)
		mode.item_selected.emit(3)
		await get_tree().create_timer(0.2).timeout
		_ok(hint.text.to_lower().contains("style"), "Style-hint noemt Style (%s)" % hint.text)
		_ok(hint.text.to_lower().contains("streak"), "Style-hint zegt dat style-punten streaks opleveren (%s)" % hint.text)
		mode.select(0)
		mode.item_selected.emit(0)
		await get_tree().create_timer(0.2).timeout

	# 4. de limietregel bij MATCH blijft
	var kills := menu.get_node_or_null("Center/Solo/KillsRow") as Control
	_ok(kills != null and kills.visible, "de limietregel (Kills) staat er nog")

	# 5. navigatie: ←→ binnen een rij, ↑↓ tussen rijen
	var r0 := groups.get_child(0) as HBoxContainer
	var r1 := groups.get_child(1) as HBoxContainer
	var a := r0.get_child(1) as Button
	var b := r0.get_child(2) as Button
	var c := r1.get_child(r1.get_child_count() - 1) as Button #zelfde kolom, of de laatste als de rij korter is
	a.grab_focus()
	await get_tree().process_frame
	await _press("ui_right")
	_ok(get_viewport().gui_get_focus_owner() == b, "→ gaat naar de volgende chip in de rij")
	await _press("ui_down")
	_ok(get_viewport().gui_get_focus_owner() == c, "↓ gaat naar de volgende rij")
	await _press("ui_up")
	_ok(get_viewport().gui_get_focus_owner() == b, "↑ gaat terug naar de rij erboven")