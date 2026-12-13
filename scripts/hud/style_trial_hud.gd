extends CanvasLayer
## HUD voor de style-trial (#325): de map, de resterende tijd, de punten van deze run en het record. De
## combo zelf staat in de gewone combo-meter van de HUD; deze laag toont alleen wat de trial erbij weet.

const MARGIN := 28.0

var _title: Label
var _clock: Label
var _points: Label
var _best: Label
var _hint: Label
var _result: Label
var _run: Node


func _ready() -> void:
	layer = 8
	var box := VBoxContainer.new()
	box.name = "StylePanel"
	box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	box.offset_left = MARGIN
	box.offset_right = -MARGIN
	box.offset_top = MARGIN
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	_title = _label("", 22)
	_clock = _label("", 64)
	_points = _label("", 26)
	_best = _label("", 18)
	box.add_child(_title)
	box.add_child(_clock)
	box.add_child(_points)
	box.add_child(_best)
	_result = _label("", 28)
	_result.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_result.offset_top = 220.0
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_result)
	_hint = _label(tr("%s restart  ·  Esc menu") % Game.prompt_text("trials_restart"), 16)
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -46.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint)


func _label(text: String, size_px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func bind(run: Node) -> void:
	if run == null:
		return
	_run = run
	if not run.finished.is_connected(_on_finished):
		run.finished.connect(_on_finished)
	if not run.run_started.is_connected(_on_started):
		run.run_started.connect(_on_started)


func _on_finished(points: int, is_best: bool) -> void:
	_result.text = (tr("NEW RECORD  ") if is_best else tr("TIME  ")) + Trials.format_points(points)
	_result.add_theme_color_override("font_color", Color(1.0, 0.87, 0.4) if is_best else Color(0.9, 0.97, 1.0))


func _on_started() -> void:
	_result.text = ""


## Elke frame vanuit main, net als de Trials-HUD.
func refresh(run: Node) -> void:
	if run == null:
		return
	_title.text = "STYLE TRIAL  %s" % Maps.display_name(run.map_id)
	_clock.text = "%.1fs" % float(run.time_left)
	var warn: bool = bool(run.running) and float(run.time_left) <= 5.0
	_clock.add_theme_color_override("font_color", Color(1.0, 0.5, 0.45) if warn else Color(0.92, 0.97, 1.0))
	if not bool(run.running) and not bool(run.finished_run):
		_points.text = "Build a combo, land it on a target"
		_result.text = ""
	else:
		_points.text = tr("%s style") % Trials.format_points(int(run.points))
	var best: int = int(run.best)
	_best.text = (tr("Best %s") % Trials.format_points(best)) if best > 0 else tr("No score yet")
