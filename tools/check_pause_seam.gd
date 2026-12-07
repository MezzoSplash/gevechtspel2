extends Node
## #488: in the pause menu only Quit carries the red seam (CrystalUi.DANGER). Leave to menu gets the
## ordinary dark seam, like Settings and Change class. Two red buttons made one misstep close the game.

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _seam(btn: Button) -> Color:
	var sb := btn.get_theme_stylebox("normal") as CrystalStyle
	if sb == null:
		# Falls back to the theme's own ChoiceChip/MenuButtonBig style.
		var type := btn.theme_type_variation if btn.theme_type_variation != &"" else &"Button"
		sb = btn.get_theme_stylebox("normal", type) as CrystalStyle
	return sb.seam_color if sb else Color.TRANSPARENT


func _ready() -> void:
	await get_tree().process_frame
	var pause := (load("res://scenes/pause.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(pause)
	await get_tree().create_timer(1.0).timeout
	if pause.has_method("_ready"):
		pass
	var leave := pause.get_node("Center/Buttons/LeaveButton") as Button
	var quit := pause.get_node("Center/Buttons/QuitButton") as Button
	var resume := pause.get_node("Center/Buttons/ResumeButton") as Button

	var danger := CrystalUi.DANGER
	# The rendered seam goes through the theme's colour space, so compare with a small tolerance.
	var q := _seam(quit)
	var near := absf(q.r - danger.r) < 0.12 and absf(q.g - danger.g) < 0.12 and absf(q.b - danger.b) < 0.12
	_ok(near, "Quit keeps the red seam (%s vs %s)" % [q.to_html(false), danger.to_html(false)])
	var l := _seam(leave)
	var far := absf(l.r - danger.r) > 0.2 or absf(l.g - danger.g) > 0.2 or absf(l.b - danger.b) > 0.2
	_ok(far,
		"Leave to menu does not wear the red seam (%s)" % _seam(leave).to_html(false))
	_ok(_seam(resume).is_equal_approx(_seam(leave)), "Resume and the others share the ordinary seam")

	pause.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("PAUSE SEAM CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
