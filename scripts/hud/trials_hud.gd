extends CanvasLayer
## HUD voor Trials (#325): klok, checkpoint-voortgang, beste tijd en de besturing. Bouwt zichzelf, zodat
## de gewone HUD (levens, munitie, scores) er niets van hoeft te weten.

const MARGIN := 28.0

var _line_label: Label
var _clock: Label
var _progress: Label
var _best: Label
var _world: Label # #426: de online ranglijst
var _hint: Label
var _result: Label
var _run: Node


func _ready() -> void:
	layer = 8
	var box := VBoxContainer.new()
	box.name = "TrialsPanel"
	box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	box.offset_left = MARGIN
	box.offset_right = -MARGIN
	box.offset_top = MARGIN
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	_line_label = _label("", 22)
	_clock = _label("0.00s", 64)
	_progress = _label("", 20)
	_best = _label("", 18)
	box.add_child(_line_label)
	box.add_child(_clock)
	box.add_child(_progress)
	box.add_child(_best)
	_world = _label("", 18)
	_world.name = "World"
	_world.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
	box.add_child(_world)
	_result = _label("", 28)
	_result.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_result.offset_top = 220.0
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_result)
	_hint = _label("", 16)
	_hint.name = "Hint"
	_hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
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
	if run.has_signal("finished") and not run.finished.is_connected(_on_finished):
		run.finished.connect(_on_finished)
	if run.has_signal("line_switched") and not run.line_switched.is_connected(_on_line_switched):
		run.line_switched.connect(_on_line_switched)


func _on_finished(ms: int, is_best: bool) -> void:
	var day_best: bool = _run != null and bool(_run.daily_record)
	var head := tr("NEW RECORD  ") if is_best else (tr("BEST TODAY  ") if day_best else tr("FINISHED  "))
	_result.text = head + Trials.format_ms(ms)
	_result.add_theme_color_override("font_color", Color(1.0, 0.87, 0.4) if is_best or day_best else Color(0.9, 0.97, 1.0))


func _on_line_switched(_i: int) -> void:
	_result.text = ""


## Elke frame vanuit main: de runner is de bron van de where.
func refresh(run: Node) -> void:
	if run == null:
		return
	var line: Dictionary = run.current_line()
	# #426: Trials draait op elke map, dus de map staat erbij.
	var daily: bool = run.is_daily()
	_line_label.text = "%s  %s · %s" % [tr("DAILY") if daily else "TRIALS", Maps.display_name(run.map_id), String(line.get("name", ""))]
	_clock.text = Trials.format_ms(int(run.run_ms))
	var best: int = int(run.best)
	_best.text = (tr("Best %s") % Trials.format_ms(best)) if best > 0 else ""
	if daily and int(run.daily_best) > 0:
		_best.text = tr("Today %s") % Trials.format_ms(int(run.daily_best)) + ("   ·   " + _best.text if best > 0 else "")
	_best.visible = _best.text != "" # no time yet: nothing to say
	var online: Node = run.get("online")
	_world.text = online.summary() if online != null and is_instance_valid(online) else ""
	var d: String = run.delta_vs_best()
	_progress.text = tr("Checkpoint %s%s%s") % [run.progress_text(), "   " if d != "" else "", d]
	# Split vs best: green ahead, red behind (only while a split is shown).
	var col := Color(0.92, 0.97, 1.0)
	if d != "" and run.has_method("ahead_of_best"):
		col = Color(0.5, 1.0, 0.6) if run.ahead_of_best() else Color(1.0, 0.5, 0.45)
	_progress.add_theme_color_override("font_color", col)
	# #596: the keys while the clock stands still, before a run and after it. On a run you look at the line.
	_hint.visible = not bool(run.running)
	if _hint.visible:
		_hint.text = tr("%s restart  ·  %s next line  ·  %s menu") % [Game.prompt_key("trials_restart"),
			Game.prompt_key("trials_next_line"), Game.prompt_key("toggle_mouse")]
