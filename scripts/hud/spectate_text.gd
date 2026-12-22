class_name SpectateText
extends Control
## What a spectator reads (#431, #596): the name of who you watch, at the bottom centre where a player has
## the speed meter, and above it for a few seconds the keys of this camera. The HUD parent keeps the rest.

const HINT_TIME := 6.0 # s after the start and after every change of camera
const HINT_FADE := 0.5

var who: Label
var hint: Label
var _t := 0.0


func _init() -> void:
	name = "SpectateText"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	who = _label("Who", 26, -80.0)
	hint = _label("Hint", 17, -116.0)


func _label(n: String, font_size: int, top: float) -> Label:
	var l := Label.new()
	l.name = n
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # comes in translated; names stay names
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = top
	l.offset_bottom = top + 34.0
	return l


## The camera changed: its keys again.
func show_hint() -> void:
	_t = HINT_TIME


## Every frame. `watched` is "" for the free camera: there is nobody to name.
func tick(delta: float, watched: String, free: bool) -> void:
	who.text = watched
	_t = maxf(_t - delta, 0.0)
	hint.visible = _t > 0.0
	hint.modulate.a = clampf(_t / HINT_FADE, 0.0, 1.0)
	if hint.visible:
		hint.text = hint_text(free) # every frame: a rebind or a controller changes the keys


static func hint_text(free: bool) -> String:
	var cam := Game.prompt_key("reload")
	if free:
		return Language.t("%s UP  ·  %s DOWN  ·  %s FASTER  ·  %s CAMERA") % [Game.prompt_key("jump"), Game.prompt_key("crouch"), Game.prompt_key("sprint"), cam]
	return Language.t("%s NEXT  ·  %s PREVIOUS  ·  %s CAMERA") % [Game.prompt_key("fire"), Game.prompt_key("zoom"), cam]
