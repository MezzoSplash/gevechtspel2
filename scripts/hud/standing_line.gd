class_name StandingLine
extends VBoxContainer
## The column under the round clock (part of the HUD): one smoke plate with the standing, and under it a
## row only while something is going on. Team modes: `12 – 9`, your own team always on the left (colour is
## never the only difference), in Defuse with your side and who is alive. FFA: `2nd · 7 / 20`; Gun Game:
## `3 / 8 · next SMG`. Rows: a flag that is not home, the bomb on the ground or planted, Overdrive's timer.
## Everything else (limits, the leader) is on the Tab board (#596). The HUD refreshes it a few times a
## second and hangs the popups under `bottom()`, so nothing here can end up under them.

const TEXT := Color(0.92, 0.93, 0.95)
const DIM := Color(0.62, 0.66, 0.72)
const TEAM_LIFT := 0.3 # team colours are made for bodies; on smoke glass they need some light
const DASH := "–"

var _plate: PanelContainer
var _own: Label
var _dash: Label
var _other: Label
var _tail: Label
var _rows: Array[Label] = [] # one per flag; Defuse uses the first
var _overdrive: Label
## The plate and rows as one string, for the checks: "1 – 0", "2nd · 7 / 20", rows on their own line.
var text: String:
	get:
		return shown_text()


func _init() -> void:
	name = "FfaStanding"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # every text comes in translated; names stay names
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -220.0
	offset_right = 220.0
	offset_top = HudLayout.STANDING_TOP
	offset_bottom = HudLayout.STANDING_TOP
	add_theme_constant_override("separation", 4)
	_plate = PanelContainer.new()
	_plate.name = "Plate"
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := CrystalUi.shard(Vector4(8, 4, 8, 4), 61, false, CrystalStyle.Side.NONE, CrystalStyle.ICE, 0.0, Vector2(16, 1))
	sb.fill = HudLayout.PANEL
	_plate.add_theme_stylebox_override("panel", sb)
	add_child(_plate)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_plate.add_child(row)
	_own = _label(row, HudLayout.SCORE_FONT)
	_dash = _label(row, HudLayout.SCORE_FONT)
	_dash.text = DASH
	_other = _label(row, HudLayout.SCORE_FONT)
	_tail = _label(row, HudLayout.STANDING_FONT)
	for i in 2:
		_rows.append(_label(self, HudLayout.ALERT_FONT))
	_overdrive = _label(self, HudLayout.STANDING_FONT)
	_overdrive.name = "OverdriveLabel"
	_overdrive.add_theme_color_override("font_color", Overdrive.GLOW_COLOR)
	_overdrive.visible = false


func _label(parent: Node, font_size: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", TEXT)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	parent.add_child(l)
	return l


## `frozen`: the match waits or counts down (there is no standing yet, but your side in Defuse does
## count). `news_up`: a popup tells the flag or bomb news right now, the row would say it twice.
func refresh(local_peer_id: int, frozen := false, news_up := false) -> void:
	var on := local_peer_id != 0 and not Game.trials and (not frozen or Game.is_defuse())
	var tail := ""
	if on and Game.is_ffa():
		tail = _ffa_text(local_peer_id)
	elif on and Game.is_defuse():
		tail = DefuseStatus.line(Game, local_peer_id)
		on = tail != ""
	_plate.visible = on and (tail != "" or not Game.is_ffa())
	_tail.text = tail
	_tail.visible = tail != ""
	for l: Label in [_own, _dash, _other]:
		l.visible = on and not Game.is_ffa()
	if _own.visible:
		var mine := maxi(Game.local_team(), 0)
		_team_score(_own, mine)
		_team_score(_other, 1 - mine)
	_show_alerts(alerts(Game, local_peer_id) if on and not news_up else [])


func _team_score(l: Label, team: int) -> void:
	l.text = str(Game.team_score(team))
	l.add_theme_color_override("font_color", team_tint(team))


static func team_tint(team: int) -> Color:
	return Player.team_color(team).lightened(TEAM_LIFT)


func _show_alerts(list: Array) -> void:
	for i in _rows.size():
		_rows[i].visible = i < list.size()
		if i < list.size():
			_rows[i].text = str(list[i][0])
			_rows[i].add_theme_color_override("font_color", list[i][1])


## What is going on with the flags or the bomb: [[text, colour], ...], empty when all is normal.
static func alerts(g: Node, my_peer: int) -> Array:
	if g.is_ctf():
		return CtfStatus.alerts(g, my_peer)
	if g.is_defuse():
		var b := DefuseStatus.bomb_line(g, my_peer, maxi(g.local_team(), 0))
		return [[b, HudLayout.POPUP_HOSTILE.lightened(TEAM_LIFT)]] if b != "" else []
	return []


func _ffa_text(local_peer_id: int) -> String:
	if Game.is_gun_game():
		_tail.add_theme_color_override("font_color", TEXT)
		return GunGame.hud_line(GunGame.level_of(Game, local_peer_id)) # #148
	var board := Game.get_scores()
	for i in board.size():
		if int(board[i].peer_id) != local_peer_id:
			continue
		var mine := int(board[i].get(Game.score_word(), 0))
		_tail.add_theme_color_override("font_color", Player.SELF_COLOR if i == 0 and mine > 0 else TEXT)
		return "%s  ·  %d / %d" % [ordinal(i + 1), mine, Game.score_limit()]
	return ""


## #388: how long Overdrive still lasts, centred under the standing. 0 hides it.
func show_overdrive(seconds: float) -> void:
	_overdrive.visible = seconds > 0.0
	if seconds > 0.0:
		_overdrive.text = "OVERDRIVE  %.1f" % seconds


## Screen y just under everything shown here; the popups start there.
func bottom() -> float:
	return offset_top + get_combined_minimum_size().y


## Every frame: the popup hangs right under this column, and the trick word and Defuse's round banner give
## way to whatever is above them. So a trick and a streak call can never share a spot (#596 A15).
func stack(popup: Control, trick: Control, defuse: DefuseHud) -> void:
	var y := bottom() + HudLayout.POPUP_GAP
	if popup:
		if not is_equal_approx(popup.offset_top, y):
			popup.offset_top = y
			popup.offset_bottom = y + HudLayout.POPUP_HEIGHT
		if popup.visible:
			y += HudLayout.POPUP_HEIGHT + HudLayout.POPUP_GAP
	if trick:
		var top := maxf(TrickPopup.TOP, y - get_parent_area_size().y * 0.5)
		if not is_equal_approx(trick.offset_top, top):
			trick.offset_top = top
			trick.offset_bottom = top + TrickPopup.HEIGHT
	if defuse:
		defuse.column_bottom = y


func shown_text() -> String:
	var plate: PackedStringArray = []
	for l: Label in [_own, _dash, _other, _tail]:
		if l.visible:
			plate.append(l.text)
	var out: PackedStringArray = []
	if _plate.visible:
		out.append(" ".join(plate))
	for l: Label in _rows + [_overdrive]:
		if l.visible:
			out.append(l.text)
	return "\n".join(out)


static func ordinal(n: int) -> String:
	if TranslationServer.get_locale().begins_with("nl"): # #432: 1e, 2e, 3e
		return "%de" % n
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1:
				suffix = "st"
			2:
				suffix = "nd"
			3:
				suffix = "rd"
	return "%d%s" % [n, suffix]
