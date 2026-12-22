class_name TrialsOnline
extends Node
## #426: de online kant van een Trials-run, een kind van de runner ("Online"). Bij elke lijn vraagt hij
## de ranglijst op bij de master (Game.master) en haalt hij de ghost van de wereld-#1, die de runner als
## gouden ghost naast je eigen ghost laat lopen. Een finish die beter is dan wat de lijst van je heeft,
## gaat met de ghost naar de master; die controleert hem (GhostCheck) en zet hem op de lijst.
##
## Niets wacht hierop: zonder master of met Settings > Online leaderboards uit blijft het stil en speel
## je gewoon lokaal.

var run: Node
## Laatste antwoorden van de master voor de lijn die nu loopt ({} = nog niets of niet bereikbaar).
var line_board := {}
var day_board := {}
var state := "off" # off, asking, ok, offline
var last_submit := {} # het laatste antwoord op een submit, voor de check
var _gen := 0 # verzoeken van een vorige lijn tellen niet meer


func _ready() -> void:
	run = get_parent()
	if run.has_signal("finished"):
		run.finished.connect(_on_finished)
	if run.has_signal("line_switched"):
		run.line_switched.connect(func(_i: int) -> void: refresh())
	refresh()


static func enabled() -> bool:
	return Game.trials_online and Game.master != null and Game.master.address != ""


## Het token voor de master; de eerste keer gemaakt en bewaard.
static func player_id() -> String:
	if Game.trials_online_id.length() < 16:
		Game.trials_online_id = Crypto.new().generate_random_bytes(16).hex_encode()
		Game.save_settings()
	return Game.trials_online_id


func _where() -> Dictionary:
	return {"map": String(run.map_id), "line": int(run.line_index)}


## Ranglijst (en bij een dagrun de daglijst) van de lijn die nu loopt opnieuw opvragen.
func refresh() -> void:
	_gen += 1
	line_board = {}
	day_board = {}
	if not enabled():
		state = "off"
		return
	state = "asking"
	var gen := _gen
	var req := _where()
	req["op"] = "board"
	req["id"] = player_id()
	Game.master.request(req, func(r: Dictionary) -> void: _on_board(gen, r, false))
	if run.is_daily():
		var dreq := req.duplicate()
		dreq["daily"] = run.daily
		Game.master.request(dreq, func(r: Dictionary) -> void: _on_board(gen, r, true))


func _on_board(gen: int, reply: Dictionary, daily: bool) -> void:
	if gen != _gen or not is_inside_tree():
		return
	if not bool(reply.get("ok", false)):
		if not daily:
			state = "offline"
		return
	if daily:
		day_board = reply
		return
	state = "ok"
	line_board = reply
	var you_first := int((reply.get("you", {}) as Dictionary).get("rank", 0)) == 1
	if bool(reply.get("ghost", false)) and not you_first:
		var req := _where()
		req["op"] = "ghost"
		Game.master.request(req, func(r: Dictionary) -> void: _on_ghost(gen, r))
	elif run.has_method("set_world_ghost"):
		run.set_world_ghost(PackedFloat32Array())


func _on_ghost(gen: int, reply: Dictionary) -> void:
	if gen != _gen or not is_inside_tree() or not bool(reply.get("ok", false)):
		return
	var data := MasterBoard.decode_ghost(reply.get("g", ""))
	if data.size() >= 8 and run.has_method("set_world_ghost"):
		run.set_world_ghost(data)


## Alleen insturen wat de lijst kan veranderen: sneller dan je tijd erop, of je staat er nog niet op.
func _on_finished(ms: int, _is_best: bool) -> void:
	if not enabled() or state == "offline":
		return
	var you: Dictionary = line_board.get("you", {})
	var day_you: Dictionary = day_board.get("you", {})
	var better := you.is_empty() or ms < int(you.get("ms", 0))
	var day_better: bool = run.is_daily() and (day_you.is_empty() or ms < int(day_you.get("ms", 0)))
	if not better and not day_better:
		return
	var req := _where()
	req.merge({"op": "submit", "ms": ms, "splits": Array(run.splits), "id": player_id(),
		"n": Game.player_name, "g": Marshalls.raw_to_base64(run.last_recording().to_byte_array())})
	if run.is_daily():
		req["daily"] = run.daily
	var gen := _gen
	Game.master.request(req, func(r: Dictionary) -> void: _on_submitted(gen, r))


func _on_submitted(gen: int, reply: Dictionary) -> void:
	last_submit = reply
	if not bool(reply.get("ok", false)):
		print("Trials: online run not accepted: %s" % str(reply.get("err", "no answer")))
	if gen == _gen and is_inside_tree():
		refresh()


## De regel(s) voor de HUD. Leeg als online uit staat, en #596: ook zolang er nog geen tijd is om te noemen.
func summary() -> String:
	match state:
		"off", "asking":
			return ""
		"offline":
			return tr("Online board unreachable.")
	var lines := [_line(line_board, tr("World")), _line(day_board, tr("Today"))]
	return "\n".join(lines.filter(func(l: String) -> bool: return l != ""))


func _line(b: Dictionary, label: String) -> String:
	var top: Array = b.get("top", [])
	if top.is_empty():
		return ""
	var rec := "%s %s" % [Trials.format_ms(int(top[0].ms)), MasterLink.clean_label(top[0].n, "Player")]
	var you: Dictionary = b.get("you", {})
	if you.is_empty():
		return tr("%s record %s") % [label, rec]
	return tr("%s #%d of %d  ·  record %s") % [label, int(you.rank), int(b.get("total", 0)), rec]
