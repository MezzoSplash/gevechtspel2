extends Node
## #250 step 2, server half: a dedicated server (main.tscn reads --server and friends from the user
## args) that writes what it believes to $LATE_JOIN_SNAPSHOT four times a second. The client half
## (check_net_late_join) joins late and compares its own picture with this. Started by
## tools/net_late_join.sh; not a check on its own.
const EVERY := 0.25

var _path := ""
var _t := 0.0
var _take_t := 0.0
const TAKE_EVERY := 4.0 # s: keep pad 0 freshly taken, so a late joiner has a non-default pad to get right

# #574: one capture before the client joins (it must be in the board it gets) and one after (it must hear it),
# one per team so they never decide the round.
const CAP_AFTER_JOIN := 1.0 # s
var _capped := [false, false]
var _joined_t := 0.0


func _ready() -> void:
	_path = OS.get_environment("LATE_JOIN_SNAPSHOT")
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game


func _process(delta: float) -> void:
	_take_t += delta
	if _take_t >= TAKE_EVERY and Game._round_active and not Pickups.state.is_empty():
		_take_t = 0.0
		var bots: Array = Game.players().filter(func(pl: Player) -> bool: return pl.is_bot)
		var pad: Dictionary = Pickups.state[0]
		if bool(pad["ready"]) and not bots.is_empty():
			Pickups._take(Game, pad, bots[0])
	if not multiplayer.get_peers().is_empty():
		_joined_t += delta
	else:
		_streaks()
	if not _capped[0] and _joined_t == 0.0:
		_capture(0)
	if not _capped[1] and _joined_t >= CAP_AFTER_JOIN:
		_capture(1)
	_t += delta
	if _path == "" or _t < EVERY:
		return
	_t = 0.0
	var f := FileAccess.open(_path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(snapshot(Game)))
	f.close()
	DirAccess.rename_absolute(_path + ".tmp", _path)


## #617/#618: until somebody joins every bot keeps a Crystal Shield and one Blackout runs, so whatever
## the joiner sees of them came with the join.
func _streaks() -> void:
	if not Game._round_active or Game.play_locked():
		return
	for p in Game.players():
		if p.is_bot and CrystalShield.for_owner(p.peer_id) == null:
			CrystalShield.launch(p)
	if float((Game.blackouts.get(-1, {}) as Dictionary).get("left", 0.0)) < 14.0:
		Blackout.grant(Game, -1)


func _capture(team: int) -> void:
	if not Game.is_ctf() or not Game._round_active:
		return
	for p in Game.players():
		if p.is_bot and p.team_id == team:
			_capped[team] = true
			CTF._capture(Game, team, p.peer_id)
			CTF._broadcast(Game)
			return


## What a late joiner must agree on: scores (with captures per player), team kills, CTF flags and captures, pickup pads, Blackouts, and HP,
## armour and Crystal Shield per pawn. Shared with the client half so both sides describe the game the same way.
static func snapshot(g: Node) -> Dictionary:
	var scores := {}
	for id in g.scores:
		var r: Dictionary = g.scores[id]
		scores[str(id)] = [int(r.get("kills", 0)), int(r.get("deaths", 0)), int(r.get("team", 0)), int(r.get("style", 0)), int(r.get("captures", 0))]
	var flags := []
	for fl in g.flags:
		flags.append([int((fl as Dictionary).get("state", 0)), int((fl as Dictionary).get("carrier", 0))])
	var pads := []
	for p in Pickups.state:
		pads.append(bool(p["ready"]))
	var pawns := {}
	for p in g.players():
		pawns[str(p.peer_id)] = [roundi(p.hp), roundi(p.armour), p.is_dead, roundi(CrystalShield.left_of(p))] # p.hp: what each machine shows (a client never fills net_hp)
	var blackouts := {}
	for peer in g.blackouts:
		blackouts[str(peer)] = [int(g.blackouts[peer].team), int(g.blackouts[peer].left / 2.0)]
	return {"blackouts": blackouts, "scores": scores, "team_kills": [int(g.team_kills[0]), int(g.team_kills[1])], "flags": flags,
		"caps": [int(g.ctf_caps[0]), int(g.ctf_caps[1])], "pads": pads, "pawns": pawns}
