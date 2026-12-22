class_name EndScreen
extends Control
## The end of a round (#595), readable in one look: who won, the final score, and at most one line about
## you. It stays until the next round freezes. At the bottom one small line: the count to that round and
## the scoreboard key. The scoreboard itself never opens by itself; while it is open the result makes
## room, the small line stays. Everything about who did what (style king, awards) is on that board.

const TITLE_FONT := 60
const TOP := 0.15 # share of the screen height above the card: the fight stays visible under it

var card: PanelContainer
var title: Label
var score_row: HBoxContainer
var best: Label
var foot: Label
var showing := false # from the round's end to the next freeze
var left := 0.0 # s to the next round; 0 = not known (the final killcam is still to come)


func _init() -> void:
	name = "EndScreen"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	card = PanelContainer.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = TOP
	card.anchor_bottom = TOP
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.custom_minimum_size = Vector2(420, 0)
	add_child(card)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	card.add_child(v)
	title = _line(TITLE_FONT, true)
	v.add_child(title)
	score_row = HBoxContainer.new()
	score_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.add_theme_constant_override("separation", 12)
	v.add_child(score_row)
	best = _line(20, false)
	v.add_child(best)
	foot = _line(22, false)
	foot.name = "Foot"
	foot.anchor_right = 1.0
	foot.anchor_top = 1.0
	foot.anchor_bottom = 1.0
	foot.offset_top = -60.0
	foot.offset_bottom = -24.0
	foot.add_theme_color_override("font_color", ScoreboardView.TEXT)
	foot.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	foot.add_theme_constant_override("outline_size", 5)
	add_child(foot)
	clear()


## Text is translated where it is made: names of players must not go through the translation.
static func _line(font_size: int, bold: bool) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	if bold:
		l.add_theme_font_override("font", CrystalUi.bold_font())
	return l


## `best_trick` is RoundStats.best_of the local player: {} when there is nothing to tell.
func show_result(winner: int, winner_name: String, local_peer_id: int, best_trick: Dictionary) -> void:
	showing = true
	left = Game.ROUND_END_TIME + Game.INTERMISSION_TIME
	var accent := HudLayout.ACCENT
	var pale := false
	if Game.is_draw(winner):
		title.text = tr("DRAW")
		accent = Color(0, 0, 0, 0)
	elif not Game.is_ffa():
		accent = Player.team_color(clampi(winner, Game.TEAM_A, Game.TEAM_B))
		title.text = tr("YOUR TEAM WINS") if int(Game.scores.get(local_peer_id, {}).get("team", -1)) == winner else tr("%s WINS") % tr(winner_name)
	elif winner == 0:
		title.text = tr("NO WINNER")
		accent = Color(0, 0, 0, 0)
	elif winner == local_peer_id:
		title.text = tr("YOU WIN")
		pale = true
	else:
		title.text = tr("%s WINS") % winner_name.to_upper()
	var ink := ScoreboardView.DARK if pale else ScoreboardView.TEXT
	title.add_theme_color_override("font_color", ink)
	_fill_score(winner, local_peer_id, ink)
	var pts := int(best_trick.get("pts", 0))
	best.visible = pts > 0
	best.text = tr("YOUR BEST TRICK  ·  %s  ·  +%d") % [str(best_trick.get("tags", "")), pts]
	if str(best_trick.get("tags", "")) == "":
		best.text = tr("YOUR BEST TRICK  ·  +%d") % pts
	best.add_theme_color_override("font_color", ink)
	var side := CrystalStyle.Side.BOTTOM if accent.a > 0.0 else CrystalStyle.Side.NONE
	var sb := CrystalUi.shard(Vector4(14, 6, 18, 8), 30, pale, side, accent, 1.0, Vector2(34, 8))
	sb.content_margin_bottom = 18
	if not pale:
		sb.fill = ScoreboardView.PANEL
	card.add_theme_stylebox_override("panel", sb)
	for side_id in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		card.set_offset(side_id, 0.0) # back to the smallest size, growing from the middle


func _fill_score(winner: int, local_peer_id: int, ink: Color) -> void:
	for c in score_row.get_children():
		score_row.remove_child(c)
		c.queue_free()
	if not Game.is_ffa():
		for part: Array in [[str(Game.team_score(Game.TEAM_A)), Player.team_color(Game.TEAM_A)], ["–", ink],
				[str(Game.team_score(Game.TEAM_B)), Player.team_color(Game.TEAM_B)]]:
			_score_part(part[0], part[1])
		return
	_score_part(ffa_score(winner, local_peer_id), ink)


func _score_part(text: String, col: Color) -> void:
	var l := _line(30, true)
	l.text = text
	l.add_theme_color_override("font_color", col)
	score_row.add_child(l)


## "14 KILLS", and when someone else won, where you came in: "14 KILLS  ·  YOU #3 WITH 9".
static func ffa_score(winner: int, local_peer_id: int) -> String:
	var rows := Game.get_scores()
	var word := Game.score_word()
	var top := 0
	var you := ""
	for i in rows.size():
		var points := int(rows[i].get(word, 0))
		if int(rows[i].peer_id) == winner:
			top = points
		elif int(rows[i].peer_id) == local_peer_id:
			you = Language.t("  ·  YOU #%d WITH %d") % [i + 1, points]
	if winner == 0:
		return you.trim_prefix("  ·  ")
	if Game.is_gun_game():
		return Language.t("LEVEL %d") % top + you
	return (Language.t("%d STYLE") if Game.is_style_mode() else Language.t("%d KILLS")) % top + you


## The server started the intermission: the one moment the count is exact for a client.
func intermission() -> void:
	left = Game.INTERMISSION_TIME


## The final killcam is over: the count starts now, it was not known before.
func killcam_finished() -> void:
	if showing:
		left = Game.ROUND_END_TIME + Game.INTERMISSION_TIME


func clear() -> void:
	showing = false
	left = 0.0
	card.visible = false
	foot.visible = false


func tick(delta: float, board_open: bool) -> void:
	card.visible = showing and not board_open
	if Game.killcam_active:
		foot.visible = false
		return
	foot.visible = left > 0.0
	left = maxf(left - delta, 0.0)
	if foot.visible:
		foot.text = tr("NEXT ROUND IN %d") % maxi(ceili(left), 1)
		if not board_open:
			foot.text += "  ·  " + tr("%s: SCORES") % scores_key()


## The keyboard's Tab is fixed (it is no action in the input map); on the pad it is a rebindable button.
static func scores_key() -> String:
	var pad := PadInput.pad_text("scoreboard") if PadInput.active else ""
	return pad if pad != "" else "TAB"
