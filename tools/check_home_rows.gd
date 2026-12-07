extends Node
## #485: het home-scherm. Toetst de maten van de vier hoofdkeuzes, de Loadout-rij (Classes,
## Killstreaks, Trials, Tutorial als 44 px-knoppen), dat alles op 800 en 720 binnen het scherm valt,
## dat de focus bij openen op Singleplayer staat en dat de navigatie alle knoppen langs gaat.
##   CHECK_SIZE=800|720
## Op de oude code faalt dit: daar staan Trials en Tutorial tussen Solo en Mp, en is er geen Loadout-rij.

var fail := 0
var _main: Node


func _ready() -> void:
	var h := int(OS.get_environment("CHECK_SIZE")) if OS.get_environment("CHECK_SIZE") != "" else 800
	get_window().size = Vector2i(1280, h)
	await get_tree().process_frame
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().create_timer(1.6).timeout
	await _measure(h)
	print("HOME ROWS CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)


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
	_ok(absf(solo.custom_minimum_size.x - 560.0) <= 1.0 and absf(_rect(solo).size.y - 60.0) <= 1.0,
		"Singleplayer 560x60 (%s)" % _rect(solo))
	_ok(absf(mp.custom_minimum_size.x - 500.0) <= 1.0, "Multiplayer 500 (%s)" % _rect(mp))
	_ok(absf(settings.custom_minimum_size.x - 410.0) <= 1.0, "Settings 410 (%s)" % _rect(settings))
	_ok(absf(quit.custom_minimum_size.x - 340.0) <= 1.0, "Quit 340 (%s)" % _rect(quit))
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
		_ok(absf(b.size.y - 44.0) <= 1.0, "%s is 44 px hoog (nu %.0f)" % [b.name, b.size.y])
		_ok(absf(b.global_position.y - small[0].global_position.y) <= 1.0, "%s staat op dezelfde regel" % b.name)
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

	# 5. de navigatie komt langs alle knoppen (dezelfde keten die pijltjes en de pad gebruiken)
	var seen: PackedStringArray = []
	var cur: Control = solo
	for _i in 24:
		if cur == null:
			break
		if not seen.has(cur.name):
			seen.append(cur.name)
		cur = cur.find_next_valid_focus()
	_ok(seen.size() >= 7, "de navigatie komt langs minstens zeven knoppen (nu %d: %s)" % [seen.size(), ", ".join(seen)])
	for want in ["SoloButton", "MpButton", "SettingsButton", "QuitButton", "ClassesButton", "StreaksButton", "TutorialButton"]:
		_ok(seen.has(want), "navigatie bereikt %s" % want)