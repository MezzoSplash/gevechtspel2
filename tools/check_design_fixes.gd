extends Node
## Design-critic round (#479, #486, #487): the settings list must stop above Back, the tutorial card
## belongs to home only, and the perf overlay starts Off (a legacy show_fps=true means FPS).

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _ready() -> void:
	await _perf_default()
	# Only the menu, not the whole game: main.tscn brings a 3D world and leaves resources at exit, and
	# this check is about two menu screens and one setting.
	var menu := (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(menu)
	await get_tree().create_timer(0.8).timeout
	await _tutorial(menu)
	await _settings_back(menu)
	print("DESIGN FIXES CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	# Free the scene before quitting: the suite runs this headless, and an instantiated main at exit
	# leaves the paged allocator complaining (exit code 1 with a green check).
	var menu_node := get_tree().root.get_node_or_null("Menu")
	if menu_node:
		menu_node.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(0 if _fails == 0 else 1)


## #486: no setting at all is Off; a legacy bool true is FPS (1), not the full block (3).
func _perf_default() -> void:
	var cfg := ConfigFile.new()
	var g := GameState.new()
	GameSettings.load_settings(g, cfg)
	_ok(g.perf_overlay == 0, "no setting at all: overlay Off (%d)" % g.perf_overlay)
	cfg.set_value("hud", "show_fps", true)
	var g2 := GameState.new()
	GameSettings.load_settings(g2, cfg)
	_ok(g2.perf_overlay == 1, "legacy show_fps=true: FPS, not Full (%d)" % g2.perf_overlay)


## #487: the one-time offer is only visible on home.
func _tutorial(menu: Node) -> void:
	await get_tree().process_frame
	var offer := menu.get_node_or_null("TutorialOffer") as Control
	if offer == null:
		_ok(true, "no tutorial offer in this config (tutorial already seen)")
		return
	for id in ["home", "solo", "mp", "settings"]:
		menu.show_screen(id)
		await get_tree().process_frame
		await get_tree().process_frame
		_ok(offer.visible == (id == "home"), "tutorial offer visible on %s: %s" % [id, offer.visible])


## #479: the list is capped so that Back (36 px) + its separation (14) + 8 px of air fit under it. The
## window cannot be resized under xvfb, so this reads the cap the panel computes instead of a rect: the
## old budget was `viewport - 210`, which let the last row of a long tab run under Back at 800 px.
func _settings_back(menu: Node) -> void:
	var panel := menu.get_node("Center/Settings/SettingsPanel") as Control
	menu.show_screen("settings")
	if panel.has_method("show_tab"):
		panel.call("show_tab", 2) # Controls, the long tab from the issue
	await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout
	var vh := get_viewport().get_visible_rect().size.y
	var cap: float = panel.custom_maximum_size.y
	var need := 210.0 + 36.0 + 14.0 + 8.0
	_ok(cap <= vh - need + 0.5, "the list is capped at %.0f, under %.0f (viewport %.0f)" % [cap, vh - need, vh])
