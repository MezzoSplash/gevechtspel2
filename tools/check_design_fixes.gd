extends Node
## Design-critic round (#479, #486, #487): the settings list must end above Back, the tutorial card
## belongs to home only, and the perf overlay starts Off (a legacy show_fps=true means FPS).
##
## The screen checks run on the real main.tscn: the 1920x1080 canvas inside an 800 px window is exactly
## what put Back on top of the list. A bare menu.tscn lays out in the window itself and hides that.

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _ready() -> void:
	_perf_default()
	# One frame first: in _ready() the root is still setting up children, so add_child() fails, and
	# add_child.call_deferred() leaves a lambda that outlives quit() ("Lambda capture was freed").
	await get_tree().process_frame
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await get_tree().create_timer(1.2).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	await _tutorial(menu)
	await _settings_back(menu)
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("DESIGN FIXES CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


## #486: no setting at all is Off; a legacy bool true is FPS (1), not the full block (3).
func _perf_default() -> void:
	var cfg := ConfigFile.new()
	var g := GameState.new()
	GameSettings.load_settings(g, cfg)
	_ok(g.perf_overlay == 0, "no setting at all: overlay Off (%d)" % g.perf_overlay)
	# #596: a first start has no file, so load_settings reads nothing and the variable itself is the default.
	_ok(GameState.new().perf_overlay == 0, "no settings file: overlay Off")
	var chosen := ConfigFile.new()
	chosen.set_value("hud", "perf_overlay", 3)
	var g3 := GameState.new()
	GameSettings.load_settings(g3, chosen)
	_ok(g3.perf_overlay == 3, "a saved choice is kept (%d)" % g3.perf_overlay)
	cfg.set_value("hud", "show_fps", true)
	var g2 := GameState.new()
	GameSettings.load_settings(g2, cfg)
	_ok(g2.perf_overlay == 1, "legacy show_fps=true: FPS, not Full (%d)" % g2.perf_overlay)


## #487: the one-time offer is only visible on home.
func _tutorial(menu: Node) -> void:
	await get_tree().process_frame
	var offer := menu.get_node_or_null("TutorialOffer") as Control
	if offer == null:
		print("  SKIP no tutorial offer in this config (already seen)")
		return
	for id in ["home", "solo", "mp", "settings"]:
		menu.show_screen(id)
		await get_tree().process_frame
		await get_tree().process_frame
		_ok(offer.visible == (id == "home"), "tutorial offer visible on %s: %s" % [id, offer.visible])


## #479: with Controls scrolled to its end, the bottom of the last row must sit 8 px above Back. Real
## rects on the real canvas, not the height formula the panel uses to size itself.
func _settings_back(menu: Node) -> void:
	menu.show_screen("settings")
	var panel := menu.get_node("Center/Settings/SettingsPanel") as ScrollContainer
	if panel.has_method("show_tab"):
		panel.call("show_tab", 2) # Controls, the long tab from the issue
	await get_tree().create_timer(0.5).timeout
	# Ask the panel for its height explicitly: without a display it never gets a layout pass, and a
	# cap of -1 would make the assertion below meaningless.
	if panel.has_method("_fit_height"):
		panel.call("_fit_height")
	await get_tree().process_frame
	panel.scroll_vertical = 1 << 20 # to the bottom of the list
	await get_tree().create_timer(0.4).timeout
	var body := panel.get_node_or_null("Body") as Control
	if body == null:
		_ok(false, "no Body in the settings panel")
		return
	var last: Control = null
	for c in body.get_children():
		if c is Control and (c as Control).is_visible_in_tree() and (c as Control).size.y > 4.0:
			last = c
	if last == null:
		# Headless has no laid-out rows: the rect part needs a display, the height contract below does not.
		print("  SKIP no laid-out rows without a display; the height contract still runs")
	var back := menu.get_node("Center/Settings/BackButton") as Control
	var panel_bottom := (panel as Control).get_global_rect().end.y
	if last != null:
		var row_bottom := last.get_global_rect().end.y
		var back_top := back.get_global_rect().position.y
		_ok(row_bottom <= back_top - 8.0,
			"Controls to the end: last row ends %.1f, Back starts %.1f" % [row_bottom, back_top])
	# The VBox always keeps its 14 px separation, so the rects never overlap: what covered Back was the
	# crystal frame drawn past the panel's rect, which scales with the panel's height. The height is
	# therefore the thing to hold: the contract is viewport - 36 (Back) - 14 (separation) - 8 (air).
	var cap: float = (panel as Control).custom_maximum_size.y
	var limit := get_viewport().get_visible_rect().size.y - 36.0 - 14.0 - 8.0 - 210.0
	if cap <= 0.0:
		# No layout pass and _fit_height did not run: nothing to measure. The display run (and the
		# screenshots) carry this one; a fabricated number here would be worse than a skip.
		print("  SKIP the panel has no height without a layout pass")
	else:
		_ok(cap <= limit + 0.5, "the list is capped at %.0f, under %.0f (panel rect %.0f)" % [cap, limit, panel_bottom])
