extends Node
## #479: de Settings-lijst moet boven Back stoppen, op elke tab en op elke maat. Meet de echte recten
## in de menu-scene zoals het spel hem opent (main.tscn), op 1280x720, 1280x800 en 1920x1080.
##
## Het project tekent op 1920 breed en schaalt naar het venster, dus alle maten hieronder zijn canvas-px:
## 8 px lucht tussen lijst en Back betekent 5,3 px op een 720p-venster.
##
## Waarom een check: #489 verlaagde de lijst met 58 px, maar niets hield dat vast. Een tab die groeit
## (of een andere marge) zet de laatste rij zo weer onder Back.

const AIR := 8.0 # canvas-px lucht tussen de onderkant van de lijst en de bovenkant van Back
const SIZES := [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 1080)]

var fail := 0
var _main: Node


func _ready() -> void:
	for size in SIZES:
		await _measure_window(size)
	print("SETTINGS BACK CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if not cond:
		fail += 1
		print("FAIL ", what)


func _measure_window(size: Vector2i) -> void:
	var tag := "%dx%d" % [size.x, size.y]
	get_window().size = size
	await get_tree().process_frame
	if _main == null:
		_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
		get_tree().root.add_child(_main)
	await get_tree().create_timer(1.2).timeout
	var menu = _main.get_node("CanvasLayer/Menu")
	menu.show_screen("settings")
	var panel := menu.get_node("Center/Settings/SettingsPanel") as ScrollContainer
	var back := menu.get_node("Center/Settings/BackButton") as Control
	var tabs: Array = panel._TABS
	var canvas := get_viewport().get_visible_rect().size
	for i in tabs.size():
		panel.show_tab(i)
		await get_tree().create_timer(0.35).timeout
		panel.scroll_vertical = 1 << 20 # helemaal naar beneden, zoals een speler die de lijst afgaat
		await get_tree().create_timer(0.25).timeout
		for _f in 3:
			await get_tree().process_frame
		var pr := Rect2(panel.global_position, panel.size)
		var br := Rect2(back.global_position, back.size)
		var tab: String = String(tabs[i])
		# #596: a short tab (Access) is as high as its rows; a longer one gets at least 280 px and scrolls.
		var rows: float = (panel.get_child(0) as Control).get_combined_minimum_size().y
		_ok(pr.size.y >= minf(280.0, rows), "%s %s: de lijst is niet dichtgeklapt (%.0f px voor %.0f px rijen)" % [tag, tab, pr.size.y, rows])
		if rows < 280.0:
			print("  %s %s: %.0f px rijen in %.0f px lijst" % [tag, tab, rows, pr.size.y])
		_ok(br.position.y - pr.end.y >= AIR,
			"%s %s: de lijst stopt %.1f px boven Back (min %d)" % [tag, tab, br.position.y - pr.end.y, int(AIR)])
		_ok(br.position.y >= 0.0 and br.end.y <= canvas.y,
			"%s %s: Back staat helemaal in beeld (%.0f..%.0f van %.0f)" % [tag, tab, br.position.y, br.end.y, canvas.y])
		_ok(pr.position.y >= 0.0 and pr.end.y <= br.position.y,
			"%s %s: de lijst zelf blijft boven Back" % [tag, tab])
		if i == 0:
			print("  %s: canvas %.0fx%.0f, lijst tot %.0f, Back %.0f..%.0f" % [
				tag, canvas.x, canvas.y, pr.end.y, br.position.y, br.end.y])
