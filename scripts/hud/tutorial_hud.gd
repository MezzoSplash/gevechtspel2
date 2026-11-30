extends CanvasLayer
## #429: HUD van de movement-tutorial. Eén regel in beeld: welke stap, de prompt met de eigen toetsen
## van de speler en de klok. Gianni vindt een lap tekst in beeld storend, dus verder niets.
##
## De kaart is een CrystalStyle-schijf bovenaan; de HUD bouwt geen platte boxen (check_crystal_layout).

const MARGIN := 24.0
const WIDTH := 780.0

var _run: Node
var _card: CrystalStyle
var _step: Label
var _prompt: Label
var _clock: Label


func _ready() -> void:
	layer = 8
	var holder := Control.new()
	holder.name = "TutorialHud"
	holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.offset_top = MARGIN
	add_child(holder)

	_card = CrystalStyle.new()
	_card.fill = Color(0.05, 0.07, 0.10, 0.88)
	_card.seam_side = CrystalStyle.Side.BOTTOM
	_card.seam_color = CrystalStyle.ICE
	_card.cuts = Vector4(14, 6, 16, 8)
	_card.variant = 43
	var skin := PanelContainer.new()
	skin.name = "Card"
	skin.add_theme_stylebox_override("panel", _card)
	skin.custom_minimum_size = Vector2(WIDTH, 86)
	skin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(skin)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 18)
	pad.add_theme_constant_override("margin_right", 18)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skin.add_child(pad)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	col.add_child(head)
	_step = _label(13, Color(0.62, 0.72, 0.80))
	head.add_child(_step)
	var filler := Control.new()
	filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(filler)
	_clock = _label(13, Color(0.62, 0.72, 0.80))
	head.add_child(_clock)

	_prompt = _label(20, Color(0.93, 0.96, 1.0))
	col.add_child(_prompt)


func _label(px: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func bind(run: Node) -> void:
	_run = run
	if run.has_signal("step_changed"):
		run.step_changed.connect(_on_step)
	if run.has_signal("step_passed"):
		run.step_passed.connect(func(_i: int) -> void: refresh())
	if run.has_signal("finished"):
		run.finished.connect(func(_ms: int, _best: bool) -> void: refresh())
	refresh()


func _on_step(index: int, prompt: String) -> void:
	refresh()
	_prompt.text = prompt
	# Kort oplichten bij een nieuwe stap, zodat je ziet dat het telt.
	_card.seam_lit = 1.0
	var tw := create_tween()
	tw.tween_property(_card, "seam_lit", 0.25, 0.6)


func refresh() -> void:
	if _run == null or not is_instance_valid(_run):
		return
	var total: int = (_run.checkpoints.size() - 1) if _run.checkpoints.size() > 0 else 0
	var at: int = mini(_run.next_cp, total)
	if _run.finished_run:
		_step.text = "KLAAR"
	else:
		_step.text = "STAP %d / %d" % [maxi(at, 1), total]
	_prompt.text = _run.current_prompt() if _run.has_method("current_prompt") else ""
	if _run.finished_run:
		_step.text = "KLAAR"
		_prompt.text = "Elke techniek gehad. Nu in een match."


func _process(_delta: float) -> void:
	if _run == null or not is_instance_valid(_run):
		return
	_clock.text = Trials.format_ms(_run.run_ms)
