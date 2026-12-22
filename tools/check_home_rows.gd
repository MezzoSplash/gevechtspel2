extends Node
## #485: het home-scherm. Toetst de maten van de vier hoofdkeuzes, de Loadout-rij (Classes,
## Killstreaks, Trials, Tutorial als 44 px-knoppen), dat alles op 800 en 720 binnen het scherm valt,
## dat de focus bij openen op Singleplayer staat en dat de navigatie alle knoppen langs gaat. #426: de
## DAILY TRIAL-kaart rechts, binnen het scherm, niet over de NEW HERE-kaart, en bereikbaar met →. #325: de
## STYLE TRIAL-regel op die kaart, met ↓ vanaf de dag-START en weer ↑. #427/#428: daaronder de CAREER-regel
## (OPEN), ↓ vanaf STYLE-START, ← naar Tutorial, en OPEN opent het Career-scherm.
##   CHECK_SIZE=800|720
## Op de oude code faalt dit: daar staan Trials en Tutorial tussen Solo en Mp, en is er geen Loadout-rij.

var fail := 0
var _main: Node


func _ready() -> void:
	var h := int(OS.get_environment("CHECK_SIZE")) if OS.get_environment("CHECK_SIZE") != "" else 800
	await _open(h)
	await _measure(h)
	await _day_card_fits(h)
	print("HOME ROWS CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)


func _open(h: int) -> void:
	get_window().size = Vector2i(1280, h)
	await get_tree().process_frame
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().create_timer(1.6).timeout


## #559: de hele dagkaart in beeld op 800 en 720, met en zonder NEW HERE-kaart, met en zonder de regel
## "World record". Die regel zetten we hier zelf: of de master vandaag een record heeft, wisselt per dag.
func _day_card_fits(h: int) -> void:
	var seen := Tutorial.seen()
	for size_h: int in [h, 720]:
		for with_offer: bool in [true, false]:
			if with_offer:
				Tutorial.reset_seen()
			else:
				Tutorial.mark_seen()
			_main.queue_free()
			await get_tree().process_frame
			await _open(size_h)
			var menu := _main.get_node("CanvasLayer/Menu") as Control
			var skin := menu.get_node(MenuDailyCard.NAME + "/Skin") as Control
			var offer := menu.get_node_or_null("TutorialOffer") as Control
			var world := skin.find_child("WorldBest", true, false) as Label
			_ok((offer != null and offer.is_visible_in_tree()) == with_offer, "NEW HERE-kaart op home: %s" % with_offer)
			for record: String in ["World record 0:39.8 ABCDEFGHIJKLMNOP", ""]:
				world.text = record
				world.visible = record != ""
				skin.reset_size()
				await get_tree().process_frame
				await get_tree().process_frame
				var what := "1280x%d, NEW HERE %s, record %s" % [size_h, with_offer, record != ""]
				print("  dagkaart %s: %s in %s" % [what, _rect(skin), _rect(menu)])
				_ok(world.is_visible_in_tree() == (record != ""), "de recordregel staat goed (%s)" % what)
				_ok(_rect(menu).encloses(_rect(skin)), "de dagkaart binnen het scherm (%s)" % what)
				if with_offer:
					_ok(not _rect(offer).intersects(_rect(skin)), "de dagkaart ligt niet over NEW HERE (%s)" % what)
	if seen:
		Tutorial.mark_seen()
	else:
		Tutorial.reset_seen()


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)


func _rect(n: Node) -> Rect2:
	var c := n as Control
	return Rect2(c.global_position, c.size) if c else Rect2()


func _measure(h: int) -> void:
	var menu := _main.get_node_or_null("CanvasLayer/Menu")
	var home := menu.get_node_or_null("Center/Home") as Control
	_ok(home != null, "home exists")
	if home == null:
		return
	var solo := home.get_node_or_null("SoloButton") as Button
	var mp := home.get_node_or_null("MpButton") as Button
	var settings := home.get_node_or_null("SettingsButton") as Button
	var quit := home.get_node_or_null("QuitButton") as Button
	var row := home.get_node_or_null("LoadoutRow") as HBoxContainer
	for n in [solo, mp, settings, quit, row]:
		_ok(n != null, "node exists")
	if row == null or solo == null:
		return

	for c in home.get_children():
		print("  child %s %s" % [c.name, _rect(c)])
	# 1. de vier hoofdkeuzes, aflopend in breedte, oplopend naar beneden
	_ok(absf(solo.custom_minimum_size.x - 600.0) <= 1.0 and absf(_rect(solo).size.y - 60.0) <= 1.0,
		"Singleplayer 600x60 (%s)" % _rect(solo))
	_ok(absf(mp.custom_minimum_size.x - 540.0) <= 1.0, "Multiplayer 540 (%s)" % _rect(mp))
	_ok(absf(settings.custom_minimum_size.x - 450.0) <= 1.0, "Settings 450 (%s)" % _rect(settings))
	_ok(absf(quit.custom_minimum_size.x - 380.0) <= 1.0, "Quit 380 (%s)" % _rect(quit))
	_ok(_rect(solo).end.y <= _rect(mp).position.y and _rect(mp).end.y <= _rect(settings).position.y
		and _rect(settings).end.y <= _rect(quit).position.y, "de vier staan in volgorde onder elkaar")

	# 2. de Loadout-rij: vier knoppen van 44 px, naast elkaar, op één regel
	var small: Array[Control] = []
	for c in row.get_children():
		var b := c as Control
		if b != null and b.visible:
			small.append(b)
	_ok(small.size() == 4, "Loadout-rij heeft vier knoppen (nu %d)" % small.size())
	var names: PackedStringArray = []
	for b in small:
		names.append(b.name)
		_ok(b.get_theme_font_size("font_size") >= 16, "%s is minstens 16 px (nu %d)" % [b.name, b.get_theme_font_size("font_size")])
		_ok(absf(b.size.y - 44.0) <= 1.0, "%s is 44 px hoog (nu %.0f)" % [b.name, b.size.y])
		_ok(absf(b.global_position.y - small[0].global_position.y) <= 1.0, "%s staat op dezelfde regel" % b.name)
	for b in small:
		print("  small %s w=%.0f min=%.0f font=%d" % [b.name, b.size.x, b.get_combined_minimum_size().x, b.get_theme_font_size("font_size")])
	_ok(String(", ").join(names) == "ClassesButton, StreaksButton, TrialsButton, TutorialButton",
		"de rij is Classes, Killstreaks, Trials, Tutorial (nu %s)" % ", ".join(names))
	_ok(_rect(row).end.x <= _rect(solo).end.x + 1.0, "de rij past binnen de kolom (%s / %s)" % [_rect(row), _rect(solo)])
	_ok(_rect(quit).end.y <= _rect(row).position.y, "de rij staat onder Quit")

	# 3. alles binnen het scherm, ook op 720
	for n in [solo, mp, settings, quit, row]:
		var r := _rect(n)
		_ok(r.position.y >= 0.0 and r.end.y <= h + 0.5 and r.end.x <= 1280.0 + 0.5,
			"%s binnen het scherm (%s)" % [n.name, r])

	# 4. focus bij openen op Singleplayer
	var fo := get_viewport().gui_get_focus_owner()
	_ok(fo == solo, "focus staat bij openen op Singleplayer (nu %s)" % (fo.name if fo else "niets"))

	# 5. de navigatie met echte ui_*-acties: elke stap moet de verwachte knop hebben
	await _step("ui_down", mp, "Solo ↓ Mp")
	await _step("ui_down", settings, "Mp ↓ Settings")
	await _step("ui_down", quit, "Settings ↓ Quit")
	await _step("ui_down", small[0], "Quit ↓ Classes")
	await _step("ui_right", small[1], "Classes → Killstreaks")
	await _step("ui_right", small[2], "Killstreaks → Trials")
	await _step("ui_right", small[3], "Trials → Tutorial")
	var start := menu._tutorial_start() as Button
	# #426: de DAILY TRIAL-kaart staat altijd op home; onder de NEW HERE-kaart als die er is.
	var day := menu.get_node_or_null(MenuDailyCard.NAME) as Control
	var day_start := MenuDailyCard.start_button(menu)
	var style_start := MenuDailyCard.style_button(menu)
	var clips_open := MenuDailyCard.career_button(menu)
	# De zichtbare kaart is de Skin: die groeit mee als de regel "World record" erbij komt (de echte master
	# heeft een dagrecord), de buitenste Control houdt zijn vaste 294 px. Meet dus wat de speler ziet.
	var skin := day.get_node_or_null("Skin") as Control if day != null else null
	var card_r := _rect(skin) if skin != null else Rect2()
	_ok(day != null and day.is_visible_in_tree() and day_start != null, "de DAILY TRIAL-kaart staat op home")
	_ok(style_start != null and style_start.is_visible_in_tree(), "de STYLE TRIAL-regel staat op de kaart")
	if style_start != null and day_start != null:
		_ok(_rect(style_start).position.y >= _rect(day_start).end.y, "STYLE-START staat onder de dag-START")
		_ok(card_r.encloses(_rect(style_start)), "STYLE-START binnen de kaart (%s)" % _rect(style_start))
	_ok(clips_open != null and clips_open.is_visible_in_tree(), "de CAREER-regel staat op de kaart")
	if clips_open != null and style_start != null:
		_ok(_rect(clips_open).position.y >= _rect(style_start).end.y, "OPEN staat onder STYLE-START")
		_ok(card_r.encloses(_rect(clips_open)), "OPEN binnen de kaart (%s in %s)" % [_rect(clips_open), card_r])
	if day != null:
		var r := card_r
		# Headless kan het venster een andere maat hebben dan CHECK_SIZE; de kaart hangt aan het menu.
		var screen := _rect(menu)
		_ok(screen.encloses(r), "de dagkaart binnen het scherm (%s in %s)" % [r, screen])
		_ok(r.position.x >= _rect(solo).end.x, "de dagkaart staat rechts van de menukolom (%s)" % r)
		var offer := menu.get_node_or_null("TutorialOffer") as Control
		if offer != null and offer.is_visible_in_tree():
			_ok(not _rect(offer).intersects(r), "de dagkaart ligt niet over de NEW HERE-kaart (%s / %s)" % [_rect(offer), r])
	if start != null and start.is_visible_in_tree():
		await _press("ui_right")
		_ok(get_viewport().gui_get_focus_owner() == start, "Tutorial → START van de NEW HERE-kaart")
		if day_start != null:
			await _step("ui_down", day_start, "NEW HERE-START ↓ dagkaart-START")
			if style_start != null:
				await _step("ui_down", style_start, "dagkaart-START ↓ STYLE-START")
				if clips_open != null:
					await _step("ui_down", clips_open, "STYLE-START ↓ OPEN")
					await _step("ui_down", clips_open, "OPEN ↓ blijft staan")
					await _step("ui_up", style_start, "OPEN ↑ STYLE-START")
				await _step("ui_up", day_start, "STYLE-START ↑ dagkaart-START")
			await _step("ui_up", start, "dagkaart-START ↑ NEW HERE-START")
		await _step("ui_left", small[3], "START ← Tutorial")
	elif day_start != null:
		await _step("ui_right", day_start, "Tutorial → START van de dagkaart")
		await _step("ui_right", day_start, "dagkaart-START → blijft staan")
		if style_start != null:
			await _step("ui_down", style_start, "dagkaart-START ↓ STYLE-START")
			await _step("ui_right", style_start, "STYLE-START → blijft staan")
			await _step("ui_left", small[3], "STYLE-START ← Tutorial")
			await _step("ui_right", day_start, "Tutorial → START van de dagkaart")
			if clips_open != null:
				await _step("ui_down", style_start, "dagkaart-START ↓ STYLE-START")
				await _step("ui_down", clips_open, "STYLE-START ↓ OPEN")
				await _step("ui_right", clips_open, "OPEN → blijft staan")
				await _step("ui_left", small[3], "OPEN ← Tutorial")
				await _step("ui_right", day_start, "Tutorial → START van de dagkaart")
		await _step("ui_left", small[3], "dagkaart-START ← Tutorial")
	else:
		await _step("ui_right", small[3], "Tutorial → blijft staan (geen kaart)")
	await _step("ui_up", quit, "Tutorial ↑ Quit")
	await _step("ui_down", small[0], "Quit ↓ Classes")
	await _step("ui_left", small[0], "Classes ← blijft staan")
	solo.grab_focus()
	await get_tree().process_frame
	await _step("ui_up", solo, "Solo ↑ blijft staan")
	# #428: OPEN opent Career, en Back komt weer op home uit.
	if clips_open != null:
		clips_open.pressed.emit()
		await get_tree().process_frame
		_ok(menu.career_view != null and menu.career_view.is_visible_in_tree(), "OPEN toont het Career-scherm")
		menu.show_screen("home")
		await get_tree().process_frame
		_ok(menu.get_node("Center/Home").is_visible_in_tree(), "en terug naar home")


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


func _step(action: StringName, want: Control, label: String) -> void:
	await _press(action)
	var got := get_viewport().gui_get_focus_owner()
	_ok(got == want, "%s (focus nu %s)" % [label, got.name if got else "niets"])
