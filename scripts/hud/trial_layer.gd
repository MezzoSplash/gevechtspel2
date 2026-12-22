extends CanvasLayer
## What the HUDs of Trials, the Style Trial and the tutorial share (#596): a panel at the top centre, because the minimap owns
## the top left, and no killstreak column, because there is nobody to kill.

const MARGIN := 28.0
const PANEL_W := 520.0

var _hidden: Array[CanvasItem] = []


func _panel(node_name: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = node_name
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.offset_left = -PANEL_W * 0.5
	box.offset_right = PANEL_W * 0.5
	box.offset_top = MARGIN
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	add_child(box)
	return box


func _label(text: String, size_px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The keys at the bottom. They hang over the map, and the glowing ring at your feet is almost white: an outline.
func _key_line(bottom: float) -> Label:
	var l := _label("", 16)
	l.name = "Hint"
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # it holds key names
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -bottom
	add_child(l)
	return l


## The match HUD is a sibling of this layer under main's CanvasLayer; a check may run without it.
func _match_hud() -> Hud:
	return get_parent().get_node_or_null("Hud") as Hud if get_parent() != null else null


func _hide_streaks() -> void:
	var hud := _match_hud()
	var slots := hud.get_node_or_null("StreakSlots") as CanvasItem if hud != null else null
	if slots != null and slots.visible:
		slots.visible = false
		_hidden.append(slots)


func _exit_tree() -> void:
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
