class_name RoundStats
extends RefCounted
## #324: what this machine saw of the round, for the round-end card. No new network traffic:
## - the own card (top speed, longest combo, move counts) comes from this machine's HUD feeds
##   (the speed meter and Game.combo_changed, which only ever reaches the combo's owner);
## - the lobby awards come from Game.trick_scored, which every machine already gets for every
##   trick kill (sync_trick), so every screen agrees on them.
## The HUD resets it when a round's freeze starts.

const SHOW_MOVES := 4 # move counts on the card, most first

var top_speed := 0.0 # m/s, horizontal, own pawn
var longest_combo := 0 # moves in the own longest combo
var longest_label := "" # its last moves, as the combo meter showed them
var move_counts: Dictionary = {} # "WALLRUN" -> n, own moves that counted for a combo
var tricks: Dictionary = {} # peer -> {"n": trick kills, "pts": best payout, "tags": its label}
var _combo_len := 0
var _combo_pts := 0


func reset() -> void:
	top_speed = 0.0
	longest_combo = 0
	longest_label = ""
	move_counts.clear()
	tricks.clear()
	_combo_len = 0
	_combo_pts = 0


func note_speed(mps: float) -> void:
	top_speed = maxf(top_speed, mps)


## Game.combo_changed for the own pawn. A move always adds points; the surf freeze toggles resend
## the same points (state "build"/"frozen"), so those are not moves.
func note_combo(points: int, moves_label: String, state: String) -> void:
	if state == "build" or state == "frozen":
		if points <= _combo_pts:
			return
		_combo_pts = points
		_combo_len += 1
		var parts := moves_label.split(" > ", false)
		if not parts.is_empty():
			var last := str(parts[parts.size() - 1])
			move_counts[last] = int(move_counts.get(last, 0)) + 1
		if _combo_len > longest_combo:
			longest_combo = _combo_len
			longest_label = moves_label
		return
	_combo_len = 0 # landed or bailed: the next move starts a new combo
	_combo_pts = 0


## Game.trick_scored, for every killer. `tags` is the readable label (Style.label).
func note_trick(peer_id: int, tags: String, points: int) -> void:
	var t: Dictionary = tricks.get(peer_id, {"n": 0, "pts": 0, "tags": ""})
	t.n = int(t.n) + 1
	if points > int(t.pts):
		t.pts = points
		t.tags = tags
	tricks[peer_id] = t


func best_of(peer_id: int) -> Dictionary:
	return tricks.get(peer_id, {})


## The most counted own moves, as "12 WALLRUN" strings, most first (ties by name, so it is stable).
func top_moves(n: int = SHOW_MOVES) -> PackedStringArray:
	var keys := move_counts.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ca := int(move_counts[a])
		var cb := int(move_counts[b])
		return ca > cb if ca != cb else str(a) < str(b))
	var out: PackedStringArray = []
	for k in keys.slice(0, n):
		out.append("%d %s" % [int(move_counts[k]), str(k)])
	return out


## Lobby awards: [{"title", "peer", "value"}]. Ties go to the lower peer id, so every machine
## picks the same name. `names`: peer -> display name (Game.scores rows); unknown peers are skipped.
func awards(names: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var best_peer := 0
	var best_pts := 0
	var most_peer := 0
	var most_n := 0
	var peers := tricks.keys()
	peers.sort()
	for p in peers:
		if not names.has(p):
			continue
		var t: Dictionary = tricks[p]
		if int(t.pts) > best_pts:
			best_pts = int(t.pts)
			best_peer = int(p)
		if int(t.n) > most_n:
			most_n = int(t.n)
			most_peer = int(p)
	if best_pts > 0:
		var tags := str(tricks[best_peer].tags)
		out.append({"title": "BEST TRICK", "peer": best_peer,
			"value": "+%d %s" % [best_pts, tags] if tags != "" else "+%d" % best_pts})
	if most_n >= 2:
		out.append({"title": "MOST TRICK KILLS", "peer": most_peer, "value": str(most_n)})
	return out
