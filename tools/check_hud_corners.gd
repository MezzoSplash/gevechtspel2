extends Node
## #483: de HUD-hoeken. Meet de echte recten in een draaiende match (geen formule), op 800 en 720:
## HP + gem + granaat linksonder, het wapen rechtsonder, de snelheidsmeter in het midden, de fps-teller
## uit de buurt van de wapens. Druk op de oude code af: HP zit daar in `Bottom` op 0,5 en de wapens zijn
## alle vier 122x72. Zet `CHECK_SIZE=720` voor de kleine hoogte.

const MARGIN := 36.0 # canvas-px: 24 px op een 1280x800-venster (het canvas is 1920 breed)

var fail := 0
var _main: Node


func _ready() -> void:
	var size_y := int(OS.get_environment("CHECK_SIZE")) if OS.get_environment("CHECK_SIZE") != "" else 800
	get_window().size = Vector2i(1280, size_y)
	await get_tree().process_frame
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().create_timer(2.6).timeout
	await _measure(size_y)
	print("HUD CORNERS CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if not cond:
		fail += 1
		print("FAIL ", what)


func _rect(n: Node) -> Rect2:
	var c := n as Control
	if c == null:
		return Rect2()
	return Rect2(c.global_position, c.size)


func _measure(h: int) -> void:
	# Het project tekent op 1920x1080 en schaalt naar het venster; meet dus in canvas-px.
	var hud0 := _main.get_node_or_null("CanvasLayer/Hud") as Control
	var canvas: Vector2 = hud0.size # de echte canvasmaat (1920x1200 bij een 1280x800-venster)
	var k: float = canvas.x / 1920.0
	var bottom_y: float = canvas.y - MARGIN * k
	var right_x: float = canvas.x - MARGIN * k
	var mid_x: float = canvas.x * 0.5
	var hud := _main.get_node_or_null("CanvasLayer/Hud")
	_ok(hud != null, "hud node")
	if hud == null:
		return
	var bar := hud.get_node_or_null("HpCorner/HpWrap") as Control
	var num := hud.get_node_or_null("HpCorner/HpLabel") as Control
	var gren := hud.get_node_or_null("HpCorner/Grenades") as Control
	var gem := hud.get_node_or_null("HpCorner/HpGem") as Control
	var slots := hud.get_node_or_null("WeaponCorner/Weapons") as Control
	var speed := hud.get_node_or_null("Speed") as Control
	var fps := hud.get_node_or_null("Fps") as Control
	for n in [bar, num, gren, slots, speed]:
		_ok(n != null, "node exists")
	if speed:
		speed.visible = true # de meter verschijnt pas bij beweging; voor de meting zetten we hem aan
		# Wacht tot de containers echt gesorteerd zijn: anders staan alle slots nog op hun
		# minimumpunt en keurt de check een beeld goed dat fout is.
		for _i in 6:
			await get_tree().process_frame
	if bar == null or slots == null:
		return

	var br := _rect(bar)
	# De rechterrand is het laatste ZICHTBARE slot, niet de HBox (die is breder dan zijn inhoud).
	var last_slot: Control = null
	for i in 4:
		var s := slots.get_node_or_null("Slot%d" % i) as Control
		if s != null and s.visible:
			if last_slot == null or _rect(s).end.x > _rect(last_slot).end.x:
				last_slot = s
	var wr := _rect(last_slot) if last_slot != null else _rect(slots)
	var sr := _rect(speed)
	var bot := hud.get_node_or_null("Bottom") as Control
	var kids: PackedStringArray = []
	for c in bot.get_children():
		kids.append("%s%s" % [c.name, "" if (c as Control).visible else "(hidden)"])
	print("bottom=%s children=%s" % [_rect(bot), ", ".join(kids)])
	print("rects: bar=%s num=%s gem=%s gren=%s weapons=%s speed=%s fps=%s" % [
		br, _rect(num) if num else Rect2(), _rect(gem) if gem else Rect2(),
		_rect(gren) if gren else Rect2(), wr, sr, _rect(fps) if fps else Rect2()])

	# 1. onderkant op één lijn, 24 px van de onderrand
	_ok(absf(br.end.y - bottom_y) <= 2.0, "HP-balk onderkant op de marge")
	_ok(absf(wr.end.y - bottom_y) <= 2.0, "wapen-onderkant op de marge")
	_ok(absf(sr.end.y - bottom_y) <= 2.0, "snelheidsmeter op de marge")
	# 2. 24 px van links en rechts
	var left_edge: float = MARGIN * k - 1.0
	_ok(br.position.x >= left_edge and br.position.x <= left_edge + 120.0, "HP-hoek links op de marge")
	_ok(absf(right_x - wr.end.x) <= 2.0, "wapenhoek rechts op de marge")
	# 3. de snelheidsmeter is horizontaal gecentreerd
	_ok(absf(sr.get_center().x - mid_x) <= 3.0, "snelheidsmeter gecentreerd")
	# 4. de gem staat volledig naast de balk en de granaat er los boven
	if gem:
		var gr := _rect(gem)
		_ok(gr.size.x > 8.0 and gr.size.y > 8.0, "gem heeft een maat")
		_ok(not gr.intersects(br), "gem raakt de balk niet")
		if gren:
			_ok(not gr.intersects(_rect(gren)), "gem zit niet onder de granaat")
	# 5. chips 36x28, het vastgehouden wapen groot
	for i in 4:
		var s := slots.get_node_or_null("Slot%d" % i) as Control
		if s == null or not s.visible:
			continue
		var r := _rect(s)
		if i == 0:
			_ok(r.size.x >= 100.0 and r.size.y >= 60.0, "vastgehouden wapen is groot")
		else:
			_ok(absf(r.size.x - 36.0) <= 2.0 and absf(r.size.y - 28.0) <= 2.0,
				"chip %d is 36x28 (nu %.0fx%.0f)" % [i, r.size.x, r.size.y])
	# 6. de fps-teller raakt de wapens niet
	if fps:
		_ok(not _rect(fps).intersects(wr.grow(8.0)), "fps-teller staat niet op de wapens")