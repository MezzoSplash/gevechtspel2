class_name DeathScreen
extends RefCounted
## While you are dead (part of the HUD): the dim over the view, the card about who killed you (DeathReport)
## and one line under it: when you are back or, in Defuse, whose shoulder you look over. The line has its
## own fixed spot, so it does not jump when the card comes in late or fades.

const LINE_TOP := 152.0 # px under the screen centre: under the full card
const LINE_HEIGHT := 34.0
const DIM_WATCHING := 0.14 # the view is the point then; the normal dim hides it

var layer: ColorRect
var line: Label
var report: DeathReport
var left := 0.0 # s until the respawn
var _dim := 0.0 # the layer's own alpha, from the scene


func _init(hud: Control, death_layer: ColorRect) -> void:
	layer = death_layer
	_dim = layer.color.a
	line = layer.get_node("Label") as Label
	line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # comes in translated; names stay names
	line.offset_top = LINE_TOP
	line.offset_bottom = LINE_TOP + LINE_HEIGHT
	line.add_theme_font_size_override("font_size", 20)
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	line.add_theme_constant_override("outline_size", 6)
	report = DeathReport.new()
	hud.add_child(report)
	hud.move_child(report, layer.get_index() + 1) # over the dim, under the Tab board


func died() -> void:
	left = Player.RESPAWN_TIME
	layer.visible = true


func respawned() -> void:
	layer.visible = false


## Every frame. `watched`: the pawn the Defuse camera follows, null when it follows nobody.
func tick(delta: float, watched: Player) -> void:
	if not layer.visible:
		return
	left = maxf(left - delta, 0.0)
	layer.color.a = DIM_WATCHING if watched else _dim
	line.text = line_text(left, Game.is_defuse(), watched.display_name if watched else "")


static func line_text(seconds: float, defuse: bool, watched: String) -> String:
	if watched != "":
		return Language.t("WATCHING %s") % watched.to_upper()
	if defuse:
		return "" # no respawn in a round
	return Language.t("RESPAWN IN %d") % ceili(seconds) if seconds > 0.0 else Language.t("RESPAWNING")
