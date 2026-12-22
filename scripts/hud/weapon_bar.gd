class_name WeaponBar
extends RefCounted
## The weapon slots and the grenade/knife pill at the bottom of the HUD (part of the HUD). One box
## per gun the class carries, keys 1..n in that order; the held one is pale shell with the ammo.
## The HUD owns the nodes from its scene and forwards set_ammo / set_weapon_slots / ... here.

var slots: Array[ColorRect] = []
var box_ref: Control # de houder (WeaponCorner/Weapons), gezet door de HUD
var grenade_label: Label
const HELD_SIZE := Vector2(122, 72) # het vastgehouden wapen: naam + munitie
const CHIP_SIZE := Vector2(36, 28) # de andere wapens: alleen het cijfer (#483)
var names: PackedStringArray = ["RIFLE", "PISTOL", "SHOTGUN", "SNIPER"] # the local pawn's guns
var index := 0
var ammo := 30
var mag := 30


func _init(slot_rects: Array[ColorRect], grenades: Label, holder: Control = null) -> void:
	slots = slot_rects
	grenade_label = grenades
	box_ref = holder


## Rechts uitgelijnd: het vastgehouden wapen op de marge, de chips ervoor, alles op dezelfde onderlijn.
func _place_slots(holder: Control) -> void:
	var order: Array[int] = []
	if index >= 0 and index < slots.size():
		order.append(index) # het vastgehouden wapen staat op de marge
	for i in slots.size():
		if i != index:
			order.append(i)
	var cursor := 0.0
	for i in order:
		var s := slots[i]
		if s == null or not s.visible:
			continue
		var w := s.custom_minimum_size.x
		var h := s.custom_minimum_size.y
		s.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		s.offset_left = -cursor - w
		s.offset_right = -cursor
		s.offset_top = -h
		s.offset_bottom = 0.0
		cursor += w + 8.0


func set_ammo(current: int, mag_size: int) -> void:
	ammo = current
	mag = mag_size
	refresh()


## The class decides the guns. Same names (case-insensitive): nothing to redraw.
func set_names(new_names: PackedStringArray) -> void:
	var upper: PackedStringArray = []
	for n in new_names:
		upper.append(n.strip_edges().to_upper())
	if upper == names:
		return
	names = upper
	refresh()


func set_index(i: int) -> void:
	index = clampi(i, 0, maxi(names.size() - 1, 0))
	refresh()


var _frags := 0
var _knives := 0


## Frags, and throwing knives when the class carries them, each behind the key or pad button that throws it.
func set_grenades(n: int, knives: int = 0) -> void:
	_frags = n
	_knives = knives
	refresh_keys()


## Also a few times a second: a rebound key or picking up the controller changes the text.
func refresh_keys() -> void:
	if grenade_label == null:
		return
	var line := "%s  %d" % [Game.prompt_key("grenade"), _frags]
	if _knives > 0:
		line += "    %s  %d" % [Game.prompt_key("throw_knife"), _knives]
	if grenade_label.text != line:
		grenade_label.text = line
		grenade_label.reset_size() # #483: pil zo breed als de tekst


## The grenade pill as a small smoke shard, shrunk to its text, at the end of the HP row (#65).
func style_grenades() -> void:
	if grenade_label == null:
		return
	var sb := CrystalStyle.new()
	sb.fill = HudLayout.PANEL
	sb.cuts = Vector4(6, 3, 7, 4)
	sb.variant = 21
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	grenade_label.add_theme_stylebox_override("normal", sb)
	grenade_label.add_theme_color_override("font_color", Color(0.9, 0.93, 0.96))
	grenade_label.add_theme_font_size_override("font_size", 16)
	grenade_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func refresh() -> void:
	if slots.is_empty() or slots[0] == null:
		return
	for i in slots.size():
		var slot := slots[i]
		slot.visible = i < names.size() and names[i] != ""
		if not slot.visible:
			continue
		var on := i == index
		slot.custom_minimum_size = HELD_SIZE if on else CHIP_SIZE
		# #483: chips zijn 36x28 en lijmen onderaan; het grote vak houdt de volle hoogte.
		slot.size_flags_vertical = Control.SIZE_FILL if on else Control.SIZE_SHRINK_END
		HudSkin.skin(slot)
		HudSkin.paint(slot, HudLayout.SLOT_ON if on else HudLayout.SLOT_IDLE, HudLayout.ACCENT if on else Color(0, 0, 0, 0), on)
		var name_l := slot.get_node("Name") as Label
		var ammo_l := slot.get_node("Ammo") as Label
		var key_l := slot.get_node_or_null("Key") as Label
		var ink := HudLayout.SLOT_TEXT_ON if on else Color.WHITE
		if key_l:
			key_l.text = str(i + 1)
			key_l.modulate = ink
			# Chip: het cijfer in het midden; groot vak: linksboven.
			key_l.set_anchors_and_offsets_preset(
				Control.PRESET_FULL_RECT if not on else Control.PRESET_TOP_LEFT)
			if on:
				key_l.offset_left = 8.0
				key_l.offset_top = 4.0
				key_l.offset_right = 28.0
				key_l.offset_bottom = 24.0
			key_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if not on else HORIZONTAL_ALIGNMENT_LEFT
			key_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if not on else VERTICAL_ALIGNMENT_TOP
		if ammo_l:
			ammo_l.modulate = ink
			ammo_l.visible = on
		if name_l:
			name_l.visible = on
			name_l.text = names[i]
			HudSkin.fit_label(name_l, slot.custom_minimum_size.x - 14.0, 16, 12)
			name_l.modulate = ink if on else Color(0.72, 0.74, 0.78)
		if ammo_l:
			ammo_l.text = "" if not on else ("—" if mag <= 0 else ("%d / %d" % [ammo, mag]))
	# #483: geen HBox meer — leg de vakken zelf neer, rechts uitgelijnd en onderaan gelijmd.
	if box_ref:
		_place_slots(box_ref)
