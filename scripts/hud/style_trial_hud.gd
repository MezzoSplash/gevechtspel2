extends CanvasLayer
## HUD voor de style-trial (#325): de map, de resterende tijd, de punten van deze run en het record. De
## combo zelf staat in de gewone combo-meter van de HUD; deze laag toont alleen wat de trial erbij weet.
## #553: midden-boven (linksboven ligt de minimap), een eindscherm bij nul en de herstart als vasthouden.
## #596: bij het eindscherm staat de score alleen op de kaart; klok, trucwoord en combo-meter wijken.
## De killstreak-kolom hoort niet bij de trial en is zolang verborgen.

const MARGIN := 28.0
const PANEL_W := 520.0
const END_W := 460.0

var _title: Label
var _clock: Label
var _points: Label
var _best: Label
var _hint: Label
var _hold: ProgressBar
var _result: Label # de korte kop van het eindscherm (NEW RECORD / TIME)
var _end: PanelContainer
var _end_score: Label
var _end_best: Label
var _box: VBoxContainer
var _end_hint: Label
var _run: Node
var _hidden: Array[CanvasItem] = []


func _ready() -> void:
	layer = 8
	var box := VBoxContainer.new()
	_box = box
	box.name = "StylePanel"
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.offset_left = -PANEL_W * 0.5
	box.offset_right = PANEL_W * 0.5
	box.offset_top = MARGIN
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	add_child(box)
	_title = _label("", 20)
	_clock = _label("", 56)
	_points = _label("", 24)
	_best = _label("", 17)
	for l in [_title, _clock, _points, _best]:
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
	_build_end()
	_hint = _label("", 16)
	_hint.name = "Hint"
	for l: Label in [_hint, _end_hint]:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -52.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint)
	_hold = ProgressBar.new()
	_hold.name = "RestartHold"
	_hold.show_percentage = false
	_hold.max_value = 1.0
	_hold.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hold.offset_left = -90.0
	_hold.offset_right = 90.0
	_hold.offset_top = -24.0
	_hold.offset_bottom = -18.0
	_hold.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hold.visible = false
	add_child(_hold)
	_hide_streaks()


## Het eindscherm: midden in beeld, klein genoeg dat de map erachter zichtbaar blijft.
func _build_end() -> void:
	_end = PanelContainer.new()
	_end.name = "EndPanel"
	_end.set_anchors_preset(Control.PRESET_CENTER)
	_end.offset_left = -END_W * 0.5
	_end.offset_right = END_W * 0.5
	_end.offset_top = -120.0
	_end.offset_bottom = 120.0
	_end.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end.grow_vertical = Control.GROW_DIRECTION_BOTH
	_end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A crystal shard like the death report and the board (#312), seamed in ice on top.
	var sb := CrystalUi.shard(Vector4(14, 6, 18, 8), 34, false, CrystalStyle.Side.TOP, CrystalStyle.ICE, 1.0, Vector2(22, 18))
	_end.add_theme_stylebox_override("panel", sb)
	_end.visible = false
	add_child(_end)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_end.add_child(col)
	_result = _label("", 26)
	_end_score = _label("", 54)
	_end_best = _label("", 18)
	_end_hint = _label("", 16)
	_end_hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9))
	for l in [_result, _end_score, _end_best, _end_hint]:
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)


func _label(text: String, size_px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## De killstreak-kolom van de gewone HUD (een zus van deze laag onder main's CanvasLayer).
func _hide_streaks() -> void:
	var hud := _match_hud()
	if hud == null:
		return
	var slots := hud.get_node_or_null("StreakSlots") as CanvasItem
	if slots != null and slots.visible:
		slots.visible = false
		_hidden.append(slots)


func _match_hud() -> Hud:
	return get_parent().get_node_or_null("Hud") as Hud if get_parent() != null else null


## De kaart in of uit beeld. De gewone HUD houdt zijn trucwoord en combo-meter er dan buiten.
func _show_end(on: bool) -> void:
	_end.visible = on
	_box.visible = not on
	var hud := _match_hud()
	if hud != null:
		hud.quiet.card = on


func _exit_tree() -> void:
	_show_end(false)
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()


func bind(run: Node) -> void:
	if run == null:
		return
	_run = run
	if not run.finished.is_connected(_on_finished):
		run.finished.connect(_on_finished)
	if not run.run_started.is_connected(_on_started):
		run.run_started.connect(_on_started)


func _keys_text() -> String:
	return tr("Hold %s to restart  ·  %s menu") % [Game.prompt_key("style_restart"), Game.prompt_key("toggle_mouse")]


func _on_finished(points: int, is_best: bool) -> void:
	_result.text = (tr("NEW RECORD  ") if is_best else tr("TIME  ")).strip_edges()
	_result.add_theme_color_override("font_color", Color(1.0, 0.87, 0.4) if is_best else Color(0.9, 0.97, 1.0))
	_end_score.text = tr("%s style") % Trials.format_points(points)
	# Eén regel eronder: het record dat je niet haalde, of waarom er niets staat. Een nieuw record is de score zelf.
	var best: int = int(_run.best) if _run != null else 0
	_end_best.text = "" if is_best else (tr("Best %s") % Trials.format_points(best) if best > 0 else "")
	if points <= 0:
		_end_best.text = tr("No combo landed on a target")
	_end_best.visible = _end_best.text != ""
	_show_end(true)


func _on_started() -> void:
	_show_end(false)
	_result.text = ""


## Elke frame vanuit main, net als de Trials-HUD.
func refresh(run: Node) -> void:
	if run == null:
		return
	_title.text = "STYLE TRIAL  %s" % Maps.display_name(run.map_id)
	_clock.text = "%.1fs" % float(run.time_left) # staat na de tijd stil op 0.0
	var warn: bool = bool(run.running) and float(run.time_left) <= 5.0
	_clock.add_theme_color_override("font_color", Color(1.0, 0.5, 0.45) if warn else Color(0.92, 0.97, 1.0))
	if not bool(run.running) and not bool(run.finished_run):
		_points.text = tr("Build a combo, land it on a target")
		_show_end(false)
		_result.text = ""
	else:
		_points.text = tr("%s style") % Trials.format_points(int(run.points))
	var best: int = int(run.best)
	_best.text = (tr("Best %s") % Trials.format_points(best)) if best > 0 else ""
	_best.visible = best > 0
	_hint.visible = not bool(run.running) and not _end.visible # op een run kijk je naar je doelen
	_hint.text = _keys_text()
	_end_hint.text = _hint.text
	var held: float = float(run.get("restart_hold")) if run.get("restart_hold") != null else 0.0
	_hold.visible = held > 0.0
	_hold.value = clampf(held / float(run.RESTART_HOLD), 0.0, 1.0) if held > 0.0 else 0.0
