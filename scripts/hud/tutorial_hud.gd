extends CanvasLayer
## #429: HUD van de movement-tutorial. Eén regel in beeld: welke stap, de prompt met de eigen toetsen
## van de speler en de klok. Gianni vindt een lap tekst in beeld storend, dus verder niets.
## Engels, net als de rest van de game-UI; de Nederlandse vertaling komt met #432.
##
## De kaart is een CrystalStyle-schijf bovenaan; de HUD bouwt geen platte boxen (check_crystal_layout).

const MARGIN := 24.0
const MIN_WIDTH := 300.0 # the card is as wide as its line; this keeps a short one from getting cramped

var _run: Node
var _card: CrystalStyle
var _step: Label
var _prompt: Label
var _clock: Label
var _hint: Label


func _ready() -> void:
	layer = 8
	# Eén full-screen Control als basis; de kaart hangt bovenaan in een MarginContainer met een vaste
	# hoogte (anders krimpt hij in een Control zonder container), de hint staat onderaan.
	var root := Control.new()
	root.name = "TutorialHud"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var top := MarginContainer.new()
	top.name = "TopBand"
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = MARGIN
	top.offset_bottom = MARGIN + 96.0
	top.add_theme_constant_override("margin_left", 0)
	top.add_theme_constant_override("margin_right", 0)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)

	_card = CrystalStyle.new()
	_card.fill = Color(0.05, 0.07, 0.10, 0.88)
	_card.seam_side = CrystalStyle.Side.BOTTOM
	_card.seam_color = CrystalStyle.ICE
	_card.cuts = Vector4(14, 6, 16, 8)
	_card.variant = 43
	var skin := PanelContainer.new()
	skin.name = "Skin"
	skin.add_theme_stylebox_override("panel", _card)
	skin.custom_minimum_size = Vector2(MIN_WIDTH, 86)
	skin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(skin)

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

	_hint = _label(13, Color(0.60, 0.68, 0.76))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -40.0
	_hint.offset_bottom = -18.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	root.add_child(_hint)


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
	if run.has_signal("free_roam_started"):
		run.free_roam_started.connect(refresh)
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
		_step.text = "FINISHED"
	else:
		_step.text = tr("STEP %d / %d") % [maxi(at, 1), total]
	_prompt.text = _run.current_prompt() if _run.has_method("current_prompt") else ""
	if _run.finished_run:
		_step.text = "FINISHED"
		_prompt.text = "Every technique done. Jump off the edge to free roam."
	if bool(_run.get("free_roam")):
		_step.text = "FREE ROAM"
		_prompt.text = tr("Try anything  ·  %s back to the lesson") % String(Game.prompt_text("trials_restart"))


## De hint gebruikt de acties uit Settings, zodat hij meeschuift als de speler ze herbindt of een
## controller pakt. Geen "volgende lijn": de tutorial heeft er maar een (#596).
func _controls_hint() -> String:
	return tr("%s restart  ·  %s menu") % [Game.prompt_key("trials_restart"), Game.prompt_key("toggle_mouse")]


func _process(_delta: float) -> void:
	if _run == null or not is_instance_valid(_run):
		return
	_clock.text = Trials.format_ms(_run.run_ms)
	# Plant/defuse: de naad van de kaart loopt vol terwijl je X vasthoudt.
	if _run.has_method("act_progress"):
		var p: float = _run.act_progress()
		if p > 0.0:
			_card.seam_lit = p
	# Net als bij de Trials: alleen zolang de klok stilstaat. Vrij rondlopend staat de toets al op de kaart.
	_hint.visible = not bool(_run.running) and not bool(_run.get("free_roam"))
	_hint.text = _controls_hint()
