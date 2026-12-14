class_name SettingsWidgets
extends RefCounted
## Bouwstenen van het instellingenpaneel: kopjes, hints, rijen en de controls erin.
## Los van settings_panel.gd gehaald zodat dat bestand onder de ~700 regels blijft; alles hier is
## stateless, het paneel houdt zelf de controls en de _filling-vlag bij.

const LABEL_W := 130.0
const SECTION := CrystalStyle.ICE # section captions, same as the theme's SectionLabel
const HINT := Color(0.7, 0.74, 0.8)
const VALUE := Color(0.93, 0.95, 0.97)


## Small "SETTINGS" caption over the open tab's name in the light wordmark face. Returns the page title.
static func title(body: Node, first: String) -> Label:
	var cap := Label.new()
	cap.text = "SETTINGS"
	cap.add_theme_font_override("font", CrystalUi.caps_font())
	cap.add_theme_font_size_override("font_size", 13)
	cap.add_theme_color_override("font_color", CrystalStyle.ICE)
	body.add_child(cap)
	var page_title := Label.new()
	page_title.name = "PageTitle"
	page_title.text = first
	page_title.add_theme_font_override("font", CrystalUi.light_font())
	page_title.add_theme_font_size_override("font_size", 44)
	page_title.add_theme_color_override("font_color", VALUE)
	body.add_child(page_title)
	return page_title


static func section(body: Node, text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(gap)
	# Amber caption with a thin rule running to the right edge.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"SectionLabel"
	l.add_theme_color_override("font_color", SECTION)
	head.add_child(l)
	var rule := ColorRect.new()
	rule.color = Color(SECTION.r, SECTION.g, SECTION.b, 0.25)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(rule)
	body.add_child(head)


static func hint(body: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(500, 0)
	l.custom_maximum_size = Vector2(500, -1) # width cap only; -1 = no max on that axis
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	l.theme_type_variation = &"HintLabel"
	l.add_theme_color_override("font_color", HINT)
	body.add_child(l)
	return l


static func row(body: Node, label_text: String) -> HBoxContainer:
	# Each setting sits on its own faint strip, like a modern shooter options list.
	var strip := PanelContainer.new()
	strip.theme_type_variation = &"SettingRow"
	strip.custom_minimum_size = Vector2(0, 40)
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(LABEL_W, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(l)
	strip.add_child(r)
	body.add_child(strip)
	return r


static func slider(r: HBoxContainer, lo: float, hi: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(160, 0)
	r.add_child(s)
	return s


static func value_label(r: HBoxContainer) -> Label:
	var v := Label.new()
	v.custom_minimum_size = Vector2(88, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", 19)
	v.add_theme_color_override("font_color", VALUE)
	r.add_child(v)
	return v


static func options(r: HBoxContainer, items: Array) -> OptionButton:
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		opt.add_item(str(item))
	r.add_child(opt)
	return opt


static func check(r: HBoxContainer) -> CheckBox:
	var box := CheckBox.new()
	r.add_child(box)
	return box


static func line_edit(r: HBoxContainer) -> LineEdit:
	var edit := LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(edit)
	return edit


## The number box next to a slider (2 decimals); the panel wires the two together.
static func number_box(r: HBoxContainer, lo: float, hi: float) -> SpinBox:
	var box := SpinBox.new()
	box.min_value = lo
	box.max_value = hi
	box.step = 0.01
	box.custom_minimum_size = Vector2(84, 0)
	box.select_all_on_focus = true
	r.add_child(box)
	return box


## Selects without firing item_selected, clamped to the list.
static func select_quiet(opt: OptionButton, index: int) -> void:
	if opt == null or opt.item_count <= 0:
		return
	opt.set_block_signals(true)
	opt.select(clampi(index, 0, opt.item_count - 1))
	opt.set_block_signals(false)
