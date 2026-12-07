extends Node
## #484: the HUD caption is KILLSTREAKS like the menu, every screen has the same dark back button
## (160x44, `‹  BACK`, #E7EDF5), white stays for Play/Host/Resume, and the version pill hugs its text.

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _ready() -> void:
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.2).timeout
	var menu = main.get_node("CanvasLayer/Menu")

	# 1. Back on every screen that has one, in the same dark shard.
	for path in ["Center/Settings/BackButton", "Center/Solo/BackButton", "Center/Mp/BackButton"]:
		var b := menu.get_node(path) as Button
		_ok(b.text == "‹  BACK", "%s says ‹  BACK (%s)" % [path.get_file(), b.text])
		_ok(b.custom_minimum_size == Vector2(160, 44), "%s is 160x44" % path.get_file())
		var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
		_ok(sb != null and sb.bg_color.v < 0.2, "%s is dark, not the white primary" % path.get_file())
		var col := b.get_theme_color("font_color")
		_ok(col.is_equal_approx(Color("#E7EDF5")), "%s text is #E7EDF5 (%s)" % [path.get_file(), col.to_html(false)])

	# 2. White stays the main action.
	var play := menu.get_node("Center/Home/SoloButton") as Button
	var play_sb := play.get_theme_stylebox("normal") as StyleBoxFlat
	_ok(play_sb == null or play_sb.bg_color.v > 0.5, "Play keeps the bright style")

	# 3. The HUD caption.
	var hud = main.get_node_or_null("CanvasLayer/Hud")
	var caption := ""
	if hud:
		for n in hud.find_children("*", "Label", true, false):
			if (n as Label).text.contains("STREAK"):
				caption = (n as Label).text
	_ok(caption == "KILLSTREAKS", "the HUD caption is KILLSTREAKS (%s)" % caption)

	# 4. The version pill hugs its text (#490 leftover).
	var vl := menu.get_node("VersionLabel") as Label
	var pad := 14.0 * 2.0 + 20.0 # margins left/right plus the pill's own content margins
	_ok(vl.size.x <= vl.get_minimum_size().x + pad,
		"the pill hugs the text (%.0f px for %.0f px of text)" % [vl.size.x, vl.get_minimum_size().x])

	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("STREAK AND BACK CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
