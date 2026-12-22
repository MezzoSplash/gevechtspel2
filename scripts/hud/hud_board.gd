class_name HudBoard
extends RefCounted
## The scoreboard (part of the HUD): open while Tab or the pad's Back is held, and only then (#595). It
## refreshes every REFRESH s. From a round's end to the next round it also carries two cards: the style
## king with the lobby awards, and this machine's own round. ScoreboardView builds the board itself; who
## won is on EndScreen.

const REFRESH := 0.45

var container: VBoxContainer # the HUD's $Scoreboard
var open := false
var scores: Array[Dictionary] = []
var local_peer_id := 0
var style_king: Label # after a round, above the team totals: the style king and the awards
var round_card: Label # #324, under it: this machine's own round
var stats := RoundStats.new() # #324: fed by the HUD, reset when a round's freeze starts
var _refresh_t := 0.0


func _init(board: VBoxContainer) -> void:
	container = board
	container.visible = false
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE


## The scoreboard order: MatchRules.sort_scores, the same one Game.get_scores uses.
static func sort_scores(a: Dictionary, b: Dictionary) -> bool:
	return MatchRules.sort_scores(Game, a, b)


## Rebuilds the board, keeping the cards of a finished round.
func refresh() -> void:
	for c in container.get_children():
		if c != style_king and c != round_card:
			c.queue_free()
	scores = Game.get_scores()
	scores.sort_custom(sort_scores)
	var board := ScoreboardView.build(scores, Game.is_ffa(), local_peer_id)
	container.add_child(board)
	if style_king:
		container.move_child(style_king, board.get_index())
	# #324: the own line right under the gold card (style king + awards), or under the board.
	if round_card:
		container.move_child(round_card, board.get_index() + 1)


func set_open(on: bool) -> void:
	open = on
	container.visible = on
	if on:
		_refresh_t = 0.0
		refresh()


## The round ended: its cards are on the board from now on. It does not open for them.
func round_ended() -> void:
	show_style_king()
	show_round_stats()
	if open:
		refresh()


func tick(delta: float, held: bool) -> void:
	if held != open:
		set_open(held)
	elif open:
		_refresh_t += delta
		if _refresh_t >= REFRESH:
			_refresh_t = 0.0
			refresh()


## A new round, or leaving to the menu.
func clear_cards() -> void:
	for c in [style_king, round_card]:
		if c:
			c.visible = false


## Who got the most style this round (FFA and TDM alike). A slim
## shard with a gold seam: gold is for trick rewards, and this is the round's biggest one.
func show_style_king() -> void:
	var king := Game.style_king()
	if style_king == null:
		style_king = CrystalUi.caption("", 14, HudLayout.TRICK)
		style_king.name = "StyleKing"
		style_king.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		style_king.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var sb := CrystalUi.shard(Vector4(8, 3, 10, 4), 31, false, CrystalStyle.Side.BOTTOM, HudLayout.TRICK, 1.0, Vector2(22, 6))
		sb.fill = ScoreboardView.PANEL
		style_king.add_theme_stylebox_override("normal", sb)
		# Lives in the scoreboard, right above the rows (moved there on every refresh), so it never
		# overlaps them at any window size.
		container.add_child(style_king)
	if king.is_empty():
		style_king.visible = false
		return
	style_king.text = "STYLE KING  ·  %s  ·  %d STYLE" % [str(king.name).to_upper(), int(king.style)]
	style_king.visible = true


func style_king_text() -> String:
	return style_king.text if style_king and style_king.visible else ""


## One gold card - the style king with the lobby awards under it (gold = trick rewards) - and one ice
## line for this machine's own round. Either hides when it has nothing to say.
func show_round_stats() -> void:
	if round_card == null:
		round_card = _stat_label("RoundCard", CrystalStyle.ICE)
	round_card.text = own_round_text()
	round_card.visible = round_card.text != ""
	var aw := awards_text()
	if aw == "":
		return
	style_king.text = style_king.text + "\n" + aw if style_king.visible else aw
	style_king.visible = true


## Your best trick is not in it: that is the one line about you on EndScreen.
func own_round_text() -> String:
	var line: PackedStringArray = []
	if stats.top_speed >= 1.0:
		line.append(tr("TOP SPEED %.1f m/s") % stats.top_speed)
	if stats.longest_combo >= 2:
		line.append(tr("LONGEST COMBO %d MOVES") % stats.longest_combo)
	if line.is_empty():
		return ""
	return tr("YOUR ROUND  ·  ") + "  ·  ".join(line)


func awards_text() -> String:
	var names: Dictionary = {}
	for id in Game.scores:
		names[id] = str(Game.scores[id].get("name", ""))
	var parts: PackedStringArray = []
	for a in stats.awards(names):
		parts.append("%s  ·  %s  ·  %s" % [str(a.title), str(names[a.peer]).to_upper(), str(a.value)])
	return "\n".join(parts)


func _stat_label(node_name: String, seam: Color) -> Label:
	var l := CrystalUi.caption("", 13, ScoreboardView.TEXT if seam == CrystalStyle.ICE else seam)
	l.name = node_name
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := CrystalUi.shard(Vector4(8, 3, 10, 4), 31, false, CrystalStyle.Side.BOTTOM, seam, 1.0, Vector2(22, 6))
	sb.fill = ScoreboardView.PANEL
	l.add_theme_stylebox_override("normal", sb)
	l.visible = false
	container.add_child(l)
	return l
