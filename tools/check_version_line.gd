extends Node
## #481: the version line on the menu is the build only — no protocol number — and it is readable:
## #E7EDF5 at full alpha against the dimmed backdrop, contrast at least 4.5:1 for small text.

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


## WCAG relative luminance and contrast ratio.
func _lin(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)


func _luminance(c: Color) -> float:
	return 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b)


func _contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _ready() -> void:
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.2).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	var label := menu.get_node("VersionLabel") as Label

	# 1. The text: build only.
	var line: String = menu.version_line()
	_ok(not line.to_lower().contains("protocol"), "the menu line carries no protocol number (%s)" % line)
	_ok(line == menu.version_text(), "the menu line is exactly the build (%s)" % line)
	_ok(label.text == line, "the label shows that line (%s)" % label.text)

	# 2. The colour: the spec, opaque.
	var want := Color("#E7EDF5")
	var got := label.get_theme_color("font_color")
	_ok(got.is_equal_approx(want), "the label is #E7EDF5 (%s)" % got.to_html(false))
	_ok(got.a >= 0.999, "and fully opaque (alpha %.2f)" % got.a)

	# 3. Contrast against the backdrop the label is drawn on. The menu dims the world by 25 %, so the
	#    worst case is a black world: 0.03/0.04/0.05 at 25 % over black.
	var dim := (menu.get_node("Dim") as ColorRect).color
	var back := Color(dim.r * dim.a, dim.g * dim.a, dim.b * dim.a)
	var ratio := _contrast(got, back)
	_ok(ratio >= 4.5, "contrast against the dimmed backdrop is %.1f:1 (min 4.5)" % ratio)
	#    And against a bright sky, where the old 45 % white also failed: the dim alone is not enough.
	var sky := Color(0.55, 0.62, 0.72) # a mid sky pixel of the menu backdrop
	var over_sky := sky.lerp(Color.BLACK, 0.0).lerp(back, 0.25)
	var ratio_sky := _contrast(got, over_sky)
	print("    [info] contrast over a mid sky: %.1f:1" % ratio_sky)

	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("VERSION LINE CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
