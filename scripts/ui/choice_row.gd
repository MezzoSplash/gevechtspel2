class_name ChoiceRow
extends VBoxContainer
## One match setting with every option on screen: a gold caption and a grid of toggle buttons.
## Replaces the OptionButton the menu used for map and mode - a dropdown hid the choices, its
## popup still looked like the early builds, and the current value was easy to miss.
##
## It keeps the small slice of the OptionButton API the menu already used (add_item, select,
## selected, item_count, item_selected, set_item_disabled, is_item_disabled, set_item_tooltip),
## so the match rows and their checks did not have to care which control sat behind it.

signal item_selected(index: int)

const CHIP_HEIGHT := 32.0

var selected := 0

var item_count: int:
	get:
		return _buttons.size()

var _caption: Label
var _grid: GridContainer
var _buttons: Array[Button] = []
var _hints: Array[String] = []
var _group := ButtonGroup.new()
var _quiet := false


## `columns` is how many chips share a row; the grid grows downwards.
func setup(caption: String, columns: int) -> void:
	name = caption.to_pascal_case()
	_group.allow_unpress = true # so select() can clear the old chip; a click is pushed back below
	_caption = Label.new()
	_caption.text = caption.to_upper()
	_caption.theme_type_variation = &"SectionLabel"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = maxi(columns, 1)
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	add_child(_grid)
	add_theme_constant_override("separation", 4)


func add_item(label: String, hint: String = "") -> void:
	var idx := _buttons.size()
	var b := Button.new()
	b.text = label
	b.toggle_mode = true
	b.button_group = _group
	b.theme_type_variation = &"ChoiceChip"
	b.custom_minimum_size = Vector2(0, CHIP_HEIGHT)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_ALL
	b.clip_text = true
	b.tooltip_text = hint
	b.pressed.connect(func() -> void: _pick(idx))
	_grid.add_child(b)
	_buttons.append(b)
	_hints.append(hint)
	if idx == 0:
		b.set_pressed_no_signal(true)


## #480: groepeer de chips in korte rijen met een label per soort. Dezelfde knoppen, alleen een
## andere ouder, dus select/disabled/tooltips blijven werken. Chips krimpen naar hun tekst, zodat
## "GUN GAME" niet wordt afgekapt op het smalle paneel.
func set_groups(groups: Array, chip_font: int = 16) -> void:
	if _grid:
		_grid.visible = false
	var box := VBoxContainer.new()
	box.name = "Groups"
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	for g in groups:
		var row := HBoxContainer.new()
		row.name = "Group" + String(g.get("label", ""))
		row.add_theme_constant_override("separation", 6)
		var lab := Label.new()
		lab.text = String(g.get("label", ""))
		lab.theme_type_variation = &"SectionLabel"
		lab.add_theme_font_size_override("font_size", 16)
		lab.custom_minimum_size = Vector2(56, 0)
		lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lab)
		for idx in g.get("items", []):
			if idx < 0 or idx >= _buttons.size():
				continue
			var b := _buttons[idx]
			b.reparent(row, false)
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			b.clip_text = false
			b.add_theme_font_size_override("font_size", chip_font)
			b.text = b.text.to_upper()
		box.add_child(row)
	# #480: ↑↓ gaat naar dezelfde plek in de volgende/vorige rij; ←/→ blijft binnen de rij.
	# De bovenste en onderste rij houden hun buitenste buur leeg, zodat de geometrie de weg naar
	# het veld buiten de groep (naam, kills, team) vindt. Wezen ze naar zichzelf, dan zat een
	# controller muurvast in de groep (#500 review).
	for gi in box.get_child_count():
		var row := box.get_child(gi) as HBoxContainer
		var chips: Array[Button] = []
		for c in row.get_children():
			if c is Button:
				chips.append(c as Button)
		for k in chips.size():
			var b := chips[k]
			var up_row := box.get_child(gi - 1) as HBoxContainer if gi > 0 else null
			var dn_row := box.get_child(gi + 1) as HBoxContainer if gi + 1 < box.get_child_count() else null
			if up_row != null:
				b.focus_neighbor_top = _chip_neighbor(b, up_row, k)
			if dn_row != null:
				b.focus_neighbor_bottom = _chip_neighbor(b, dn_row, k)
			# ←/→ blijft binnen de rij; zonder dit sprong hij van de laatste chip de groep uit.
			b.focus_neighbor_left = b.get_path_to(chips[maxi(k - 1, 0)])
			b.focus_neighbor_right = b.get_path_to(chips[mini(k + 1, chips.size() - 1)])


## De chip op plek `k` van `row`, of de laatste als die rij korter is; zichzelf als er geen rij is.
func _chip_neighbor(from: Button, row: HBoxContainer, k: int) -> NodePath:
	if row == null:
		return from.get_path_to(from)
	var chips: Array[Button] = []
	for c in row.get_children():
		if c is Button:
			chips.append(c as Button)
	if chips.is_empty():
		return from.get_path_to(from)
	return from.get_path_to(chips[mini(k, chips.size() - 1)])


## Move the selection without emitting item_selected (the menu mirrors two of these rows).
func select(i: int) -> void:
	if _buttons.is_empty():
		return
	i = clampi(i, 0, _buttons.size() - 1)
	selected = i
	_quiet = true
	for k in _buttons.size():
		_buttons[k].set_pressed_no_signal(k == i)
	_quiet = false


func set_item_disabled(i: int, on: bool) -> void:
	if i < 0 or i >= _buttons.size():
		return
	_buttons[i].disabled = on
	if on and _buttons[i].tooltip_text.strip_edges() == "":
		_buttons[i].tooltip_text = "Not available here."


func is_item_disabled(i: int) -> bool:
	return i >= 0 and i < _buttons.size() and _buttons[i].disabled


func set_item_tooltip(i: int, text: String) -> void:
	if i < 0 or i >= _buttons.size():
		return
	# A note (why an option is greyed out) is added under the option's own explanation; an empty note
	# restores that explanation. Never blank the chip's tooltip: it is the only place that says what
	# "CTF" or "Style FFA" means.
	var base := _hints[i]
	_buttons[i].tooltip_text = base if text.strip_edges() == "" else "%s\n%s" % [base, text]


## De chip van optie i, ook als hij in een groeprij staat (#480).
func chip_at(i: int) -> Button:
	return _buttons[i] if i >= 0 and i < _buttons.size() else null


func set_item_text(i: int, text: String) -> void:
	if i >= 0 and i < _buttons.size():
		_buttons[i].text = text


func get_item_text(i: int) -> String:
	return _buttons[i].text if i >= 0 and i < _buttons.size() else ""


## The player clicked a chip. A toggle can be clicked off again; the row always keeps one selection,
## so the click is answered by re-pressing the chip it landed on.
func _pick(idx: int) -> void:
	if _quiet or idx < 0 or idx >= _buttons.size() or _buttons[idx].disabled:
		return
	selected = idx
	_buttons[idx].set_pressed_no_signal(true)
	item_selected.emit(idx)
