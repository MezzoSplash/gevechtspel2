class_name DefuseHud
extends Control
## #161 Defuse pieces of the HUD that are not the status lines (StandingLine shows DefuseStatus.line):
## the plant/defuse progress shard under the crosshair, the round banner in the middle of the screen,
## and what the death layer says while a dead player spectates. Full-rect and mouse-transparent; the
## HUD makes it on the first Defuse frame and feeds it the death layer and the events.

const BAR_SIZE := Vector2(260, 46)
const BAR_DROP := 86.0 # px under the screen centre
const BANNER_TIME := Defuse.POST_TIME - 0.4
const BANNER_TOP := 0.30 # share of the screen height
const BANNER_TOP_COUNTDOWN := 0.17 # while the round-start countdown (at 0.33) shows: above it
var column_bottom := 0.0 # y under the standing and its popup (StandingLine.stack); the banner stays below it
var countdown_on := false # set by the HUD; the side-swap banner lands during the next freeze
const DEATH_DIM := 0.14 # the death layer's alpha while spectating (the normal one hides the view)

var bar: PanelContainer
var bar_label: Label
var _bar_style: CrystalStyle
var banner: VBoxContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_t := 0.0


func _init() -> void:
	name = "DefuseHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_bar()
	_build_banner()


func _build_bar() -> void:
	bar = PanelContainer.new()
	bar.name = "DefuseBar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 0.5
	bar.anchor_bottom = 0.5
	bar.offset_left = -BAR_SIZE.x * 0.5
	bar.offset_right = BAR_SIZE.x * 0.5
	bar.offset_top = BAR_DROP
	bar.offset_bottom = BAR_DROP + BAR_SIZE.y
	_bar_style = CrystalUi.shard(Vector4(12, 6, 12, 6), 71, false, CrystalStyle.Side.BOTTOM, CrystalStyle.ICE, 0.0, Vector2(16, 6))
	bar.add_theme_stylebox_override("panel", _bar_style)
	bar_label = CrystalUi.caption("", 15, Color(0.92, 0.94, 0.97))
	bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(bar_label)
	bar.visible = false
	add_child(bar)


func _build_banner() -> void:
	banner = VBoxContainer.new()
	banner.name = "DefuseBanner"
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.anchor_top = BANNER_TOP
	banner.anchor_bottom = BANNER_TOP
	banner.offset_left = -360
	banner.offset_right = 360
	banner.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_title = CrystalUi.caption("", 44, Color.WHITE)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_override("font", CrystalUi.bold_font())
	_banner_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_banner_title.add_theme_constant_override("outline_size", 8)
	banner.add_child(_banner_title)
	_banner_sub = CrystalUi.caption("", 16, Color(0.9, 0.92, 0.95))
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_banner_sub.add_theme_constant_override("outline_size", 5)
	banner.add_child(_banner_sub)
	banner.visible = false
	add_child(banner)


## Progress of the plant or defuse this machine should see: its own, or the spectated player's.
## [label, share 0..1] or [] when there is none.
static func progress_for(g: Node, peers: Array) -> Array:
	var d: Dictionary = g.defuse
	if d.is_empty() or int(d.act) == Defuse.ACT_NONE or not peers.has(int(d.actor)):
		return []
	var planting := int(d.act) == Defuse.ACT_PLANT
	var total := Defuse.PLANT_TIME if planting else Defuse.DEFUSE_TIME
	var left := maxf(total - float(d.prog), 0.0)
	return ["%s  %.1f" % [Language.t("PLANTING" if planting else "DEFUSING"), left], clampf(float(d.prog) / total, 0.0, 1.0)]


func show_banner(title: String, sub: String, good: bool) -> void:
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", HudLayout.POPUP_FRIENDLY if good else HudLayout.POPUP_HOSTILE)
	_banner_sub.text = sub.to_upper()
	banner.visible = true
	banner.modulate.a = 1.0
	_banner_t = BANNER_TIME


func banner_text() -> String:
	return _banner_title.text if banner.visible else ""


## Every frame from the HUD while Defuse runs. `death` is the HUD's death layer, `me` the local pawn,
## `watched` the pawn the spectator camera follows (null when not spectating).
func tick(delta: float, me: Player, death: ColorRect, watched: Player) -> void:
	var top := BANNER_TOP_COUNTDOWN if countdown_on else BANNER_TOP
	banner.anchor_top = top
	banner.anchor_bottom = top
	banner.offset_top = maxf(column_bottom - size.y * top, 0.0)
	var peers: Array = []
	if me:
		peers.append(me.peer_id)
	if watched:
		peers.append(watched.peer_id)
	var prog := progress_for(Game, peers)
	bar.visible = not prog.is_empty()
	if bar.visible:
		bar_label.text = str(prog[0])
		_bar_style.seam_lit = float(prog[1])
		_bar_style.seam_color = CrystalStyle.ICE if int(Game.defuse.act) == Defuse.ACT_DEFUSE else CrystalUi.DANGER
		bar.queue_redraw()
	if _banner_t > 0.0:
		_banner_t -= delta
		banner.modulate.a = clampf(_banner_t / 0.5, 0.0, 1.0)
		if _banner_t <= 0.0:
			banner.visible = false
	_tick_death(death, me, watched)


var _death_saved: Dictionary = {} # the death layer as the scene made it, put back by restore_death


## While dead in a running Defuse round the death layer is a light dim and says who you watch.
func _tick_death(death: ColorRect, me: Player, watched: Player) -> void:
	if death == null or not death.visible or me == null:
		return
	var label := death.get_node_or_null("Label") as Label
	if label == null:
		return
	if _death_saved.is_empty():
		_death_saved = {"alpha": death.color.a, "text": label.text, "top": label.offset_top, "bottom": label.offset_bottom,
			"left": label.offset_left, "right": label.offset_right}
	death.color.a = DEATH_DIM if watched else float(_death_saved.alpha)
	label.text = tr("ELIMINATED") + ("\n%s" % watched.display_name.to_upper() if watched else "")
	# Low in the middle, under the crosshair and the round banner: the view is the point now.
	label.offset_top = 150.0
	label.offset_bottom = 230.0
	label.offset_left = -320.0
	label.offset_right = 320.0


## Out of Defuse: the death layer says RESPAWNING again, where it always did.
func restore_death(death: ColorRect) -> void:
	if _death_saved.is_empty() or death == null:
		return
	var label := death.get_node_or_null("Label") as Label
	death.color.a = float(_death_saved.alpha)
	if label:
		label.text = str(_death_saved.text)
		label.offset_top = float(_death_saved.top)
		label.offset_bottom = float(_death_saved.bottom)
		label.offset_left = float(_death_saved.left)
		label.offset_right = float(_death_saved.right)
	_death_saved.clear()
	bar.visible = false
	banner.visible = false
	_banner_t = 0.0
