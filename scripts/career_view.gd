class_name CareerView
extends VBoxContainer
## Main menu → Career (#428): wat er tussen sessies bewaard blijft (CareerStats). Twee tabs:
## STATS (kills tegen spelers en bots apart, deaths, style, beste combo en trick, de meest gebruikte
## wapens, tricks en maps) en CHALLENGES (de uitdagingen met hun voortgang). CLIPS gaat naar het
## Clips-scherm (#427); Back daar komt hier terug.

signal back_pressed
signal clips_pressed

const TEXT := Color(0.93, 0.94, 0.97)
const TEXT_DIM := Color(0.62, 0.66, 0.72)
const DONE := Color(1.0, 0.86, 0.2)
const TOP_N := 5

var tab := "stats"
var stats: Dictionary = {}
var _tabs := {} # "stats" / "challenges" / "clips" -> Button
var _scroll: ScrollContainer
var _body: Control
var _back: Button


func _ready() -> void:
	custom_minimum_size = Vector2(760, 0)
	add_theme_constant_override("separation", 10)
	_build()
	refresh()


func _build() -> void:
	var top := Control.new()
	top.name = "TopBand"
	top.custom_minimum_size = Vector2(0, 16)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var title := Label.new()
	title.name = "Title"
	title.text = "CAREER"
	title.add_theme_font_size_override("font_size", 28)
	add_child(title)
	var row := HBoxContainer.new()
	row.name = "Tabs"
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for id in ["stats", "challenges", "clips"]:
		var b := Button.new()
		b.name = str(id).capitalize() + "Tab"
		b.text = str(id).to_upper()
		b.theme_type_variation = &"MenuButtonBig"
		b.add_theme_font_size_override("font_size", 16)
		b.custom_minimum_size = Vector2(150, 44)
		b.toggle_mode = id != "clips"
		b.pressed.connect(_on_tab.bind(id))
		row.add_child(b)
		_tabs[id] = b
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.custom_minimum_size = Vector2(0, 360)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_back = Button.new()
	_back.name = "BackButton"
	CrystalUi.back_button(_back)
	_back.pressed.connect(func() -> void: back_pressed.emit())
	add_child(_back)
	_wire_focus()


func _on_tab(id: String) -> void:
	if id == "clips":
		clips_pressed.emit()
		return
	tab = id
	refresh()


## Leest de stand opnieuw (de tracker schrijft eerst weg wat hij nog had) en bouwt de tab.
func refresh() -> void:
	var tracker := get_tree().get_first_node_in_group("career_tracker") as CareerTracker if is_inside_tree() else null
	if tracker:
		tracker.reload()
		stats = tracker.stats
	else:
		stats = CareerStats.load_stats()
	for id in _tabs.keys():
		if (_tabs[id] as Button).toggle_mode:
			(_tabs[id] as Button).set_pressed_no_signal(id == tab)
	_back.focus_neighbor_top = _back.get_path_to(_tabs[tab])
	var n_clips := KillcamClips.list().size()
	(_tabs["clips"] as Button).text = "CLIPS (%d)" % n_clips if n_clips > 0 else "CLIPS"
	if _body:
		_scroll.remove_child(_body)
		_body.queue_free()
	_body = _build_stats() if tab == "stats" else _build_challenges()
	_scroll.add_child(_body)


func first_button() -> Control:
	return _tabs[tab]


func tab_button(id: String) -> Button:
	return _tabs.get(id) as Button


func back_button() -> Button:
	return _back


## De regels van de STATS-tab als tekst, voor de check en de pagina zelf: [label, waarde].
func stat_lines() -> Array[PackedStringArray]:
	var d := stats
	var out: Array[PackedStringArray] = []
	var kp := int(d.kills.get("p", 0))
	var kb := int(d.kills.get("b", 0))
	# #596: the split only when there is something to split; empty rows and blocks stay away.
	var split := tr("%d  ·  %d vs players  ·  %d vs bots") % [kp + kb, kp, kb]
	out.append(PackedStringArray(["Kills", split if kp > 0 and kb > 0 else str(kp + kb)]))
	var deaths := int(d.deaths)
	out.append(PackedStringArray(["Deaths", str(deaths)]))
	out.append(PackedStringArray(["K/D", "%.2f" % (float(kp + kb) / float(maxi(deaths, 1)))]))
	out.append(PackedStringArray(["Style earned", Trials.format_points(int(d.style))]))
	if int(d.best_combo) > 0:
		out.append(PackedStringArray(["Best combo", Trials.format_points(int(d.best_combo))]))
	if int(d.best_trick) > 0:
		out.append(PackedStringArray(["Best trick kill", Trials.format_points(int(d.best_trick))]))
	return out


func _build_stats() -> Control:
	var cols := HBoxContainer.new()
	cols.name = "Stats"
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 28)
	var left := _column(cols)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	left.add_child(grid)
	for line in stat_lines():
		grid.add_child(_label(line[0], 16, TEXT_DIM))
		grid.add_child(_label(line[1], 16, TEXT))
	_section(left, "WEAPONS", _top_lines(stats.weapons, func(id: String) -> String: return Game.weapon_display_name(StringName(id))))
	var right := _column(cols)
	_section(right, "TRICKS", _top_lines(stats.tricks, func(id: String) -> String: return str(Style.LABELS.get(StringName(id), id.to_upper()))))
	var maps: Array[String] = []
	for id in CareerStats.top(stats.maps, TOP_N):
		maps.append("%s  %d" % [Maps.display_name(StringName(id)), int(stats.maps[id])])
	_section(right, "MAPS", maps)
	return cols


func _top_lines(bucket: Dictionary, name_of: Callable) -> Array[String]:
	var out: Array[String] = []
	for id in CareerStats.top(bucket, TOP_N):
		var row: Dictionary = bucket[id]
		var p := int(row.get("p", 0))
		var line := "%s  %d" % [name_of.call(id), p + int(row.get("b", 0))]
		if p > 0:
			line += tr("  (%d vs players)") % p
		out.append(line)
	return out


func _build_challenges() -> Control:
	var grid := GridContainer.new()
	grid.name = "Challenges"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	for c in CareerStats.CHALLENGES:
		var done := CareerStats.is_complete(stats, c)
		var panel := PanelContainer.new()
		panel.name = "Challenge_" + str(c.id)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel", CrystalUi.shard(Vector4(0, 8, 0, 8), 0, false,
			CrystalStyle.Side.LEFT, DONE if done else CrystalStyle.ICE, 1.0, Vector2(12, 6)))
		grid.add_child(panel)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		panel.add_child(v)
		var head := HBoxContainer.new()
		v.add_child(head)
		var title := _label(str(c.text), 16, DONE if done else TEXT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		var amount := _label(challenge_text(c), 14, DONE if done else TEXT_DIM)
		amount.name = "Amount"
		head.add_child(amount)
		var bar := ProgressBar.new()
		bar.name = "Bar"
		bar.max_value = float(c.n)
		bar.value = float(CareerStats.progress(stats, c))
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		v.add_child(bar)
	return grid


func challenge_text(c: Dictionary) -> String:
	if CareerStats.is_complete(stats, c):
		return "DONE"
	var p := CareerStats.progress(stats, c)
	if str(c.kind) in ["combo", "style"]:
		return "%s / %s" % [Trials.format_points(p), Trials.format_points(int(c.n))]
	return "%d / %d" % [p, int(c.n)]


func _column(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	parent.add_child(v)
	return v


func _section(parent: Control, title: String, lines: Array[String]) -> void:
	if lines.is_empty():
		return
	parent.add_child(_label(title, 15, CrystalStyle.ICE))
	for l in lines:
		parent.add_child(_label(l, 16, TEXT))


func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


## ←/→ tussen de tabs, ↓ naar Back, en vanaf Back ↑ naar de open tab.
func _wire_focus() -> void:
	var ids := ["stats", "challenges", "clips"]
	for i in ids.size():
		var b: Button = _tabs[ids[i]]
		b.focus_neighbor_left = b.get_path_to(_tabs[ids[maxi(i - 1, 0)]])
		b.focus_neighbor_right = b.get_path_to(_tabs[ids[mini(i + 1, ids.size() - 1)]])
		b.focus_neighbor_bottom = b.get_path_to(_back)
		b.focus_neighbor_top = b.get_path_to(b)
	_back.focus_neighbor_top = _back.get_path_to(_tabs["stats"])
