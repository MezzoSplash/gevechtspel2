extends PanelContainer
## Style-stats van de eigen ronde op het eindscherm (#324, eerste slice: alleen je eigen kaart).
##
## Alles komt uit wat er al is: de snelheid van de eigen pawn, de combo's en de beste trick uit
## `Game`. Er gaat dus niets over de lijn en NET_VERSION blijft staan. Een lobby-brede kaart en de
## drie awards voor de lobby vragen wél een bericht aan het eind van de ronde; dat is een aparte
## slice met een protocolwijziging.

const TOP_SPEED_MIN := 0.0

var _speed := 0.0 # hoogste snelheid van deze ronde (m/s)
var _moves := {"wallrun": 0, "dive": 0, "roll": 0, "surf": 0, "grapple": 0}
var _last_move := 0
var _was_surfing := false
var _rows: VBoxContainer = null
var _live := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	custom_minimum_size = Vector2(520, 190)
	# Eigen kader in de kristalstijl (geen platte box: dat is een HUD-regel), met een gouden naad
	# onderaan omdat goud hier de trick-beloning is.
	var sb := CrystalStyle.new()
	sb.fill = Color(0.05, 0.07, 0.1, 0.9)
	sb.seam_color = Color(0.85, 0.68, 0.3, 0.9)
	sb.seam_side = CrystalStyle.Side.BOTTOM
	sb.cuts = Vector4(10, 4, 12, 6)
	sb.variant = 7
	add_theme_stylebox_override("panel", sb)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	add_child(pad)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 6)
	pad.add_child(panel)
	var head := Label.new()
	head.name = "Head"
	head.text = "JOUW RONDE"
	panel.add_child(head)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", 4)
	panel.add_child(_rows)


## Elke tick tijdens een ronde: alleen de eigen pawn telt mee.
func sample(pawn: Player, delta: float) -> void:
	if pawn == null or not is_instance_valid(pawn):
		return
	_live = true
	var fast := Vector2(pawn.velocity.x, pawn.velocity.z).length()
	_speed = maxf(_speed, fast)
	var mv := int(pawn.move_fx)
	if mv != _last_move:
		match mv:
			Player.MOVE_WALLRUN:
				_moves["wallrun"] += 1
			Player.MOVE_DIVE:
				_moves["dive"] += 1
			Player.MOVE_ROLL:
				_moves["roll"] += 1
		_last_move = mv
	# Surfen: de pawn kent zijn eigen staat; één tel per keer dat hij op een helling glijdt.
	var surfing: bool = pawn._surf_t > 0.0
	if surfing and not _was_surfing:
		_moves["surf"] += 1
	_was_surfing = surfing


## Bij het einde van de ronde: vul de kaart met de eigen cijfers uit `Game`.
func show_for(game: Node, peer_id: int) -> void:
	var combo := 0
	var tricks: Array = []
	if game != null and game.has_method("combo_of"):
		var c: Dictionary = game.combo_of(peer_id)
		combo = int(c.get("pts", 0))
		tricks = c.get("tricks", [])
	var best := ""
	var best_pts := 0
	if game != null and game.best_trick is Dictionary:
		var bt: Dictionary = game.best_trick
		best = String(bt.get("name", ""))
		best_pts = int(bt.get("pts", 0))
	set_rows(_speed, combo, tricks, best, best_pts, _moves)
	visible = true


## Zet de regels; los van `show_for`, zodat de check het zonder match kan testen.
func set_rows(speed: float, combo_pts: int, tricks: Array, best_name: String, best_pts: int, moves: Dictionary) -> void:
	if _rows == null:
		return
	for c in _rows.get_children():
		c.queue_free()
	_add("Top speed", "%.1f m/s" % speed)
	_add("Langste combo", "%d punten%s" % [combo_pts, (" · " + ", ".join(tricks)) if not tricks.is_empty() else ""])
	_add("Beste trick", ("%s · %d" % [best_name, best_pts]) if best_name != "" else "—")
	_add("Moves", "wallrun %d · surf %d · dive %d · roll %d · grapple %d" % [
		int(moves.get("wallrun", 0)), int(moves.get("surf", 0)), int(moves.get("dive", 0)),
		int(moves.get("roll", 0)), int(moves.get("grapple", 0))])


func _add(label: String, value: String) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(120, 0)
	var v := Label.new()
	v.text = value
	v.name = "Value_" + label.replace(" ", "_")
	row.add_child(l)
	row.add_child(v)
	_rows.add_child(row)


## Nieuwe ronde: tellers terug naar nul.
func reset() -> void:
	_speed = TOP_SPEED_MIN
	_moves = {"wallrun": 0, "dive": 0, "roll": 0, "surf": 0, "grapple": 0}
	_last_move = 0
	_live = false
	visible = false
