extends Node
## Both halves of the LOS net check (#384) hang one of these in the tree: after every chain kill it
## prints whether the body came along to the hands, and whether it was still there most of a second
## later (a claim or a correction that pulls it back shows up here). tools/net_los.sh compares the
## `LOS BODY` lines of the server with those of the client.
const NEAR_M := 2.5 # the widest search ring (2 m) plus one tick of flight
const HOLD_S := 0.8 # shorter than the client half waits between two bashes

var peer := 0
var fails := 0
var seen := 0
var _hands: LosHands
var _kills := 0
var _at := Vector3.INF
var _far := 0.0
var _left := 0.0
var _corr := 0


func _physics_process(delta: float) -> void:
	var p := Game.player_for_peer(peer)
	if p == null:
		return
	if _at.is_finite():
		_far = maxf(_far, p.global_position.distance_to(_at))
		_left -= delta
		if _left <= 0.0:
			_at = Vector3.INF
			_say(_far < 0.5, "the body stayed where it landed (%.2f m off)" % _far)
			var n := CorrectionLog.counted(peer) - _corr # the server log merges them into one line per 30 s
			_say(n == 0, "no claim was refused after the landing (%d)" % n)
	var hands := LosHands.for_owner(peer)
	if hands != _hands:
		_hands = hands
		_kills = 0
	if hands == null or hands.kills == _kills:
		return
	_kills = hands.kills
	seen += 1
	var b := p.global_position
	var h := hands.global_position
	var flat := Vector2(b.x - h.x, b.z - h.z).length()
	_say(flat < NEAR_M and b.y < h.y + 0.1, "kill %d: the body came along to the hands (%.1f m beside, %.1f m under)" % [_kills, flat, h.y - b.y])
	print("LOS BODY %d %.2f %.2f %.2f" % [_kills, b.x, b.y, b.z])
	_at = b
	_corr = CorrectionLog.counted(peer)
	_far = 0.0
	_left = HOLD_S


func _say(ok: bool, what: String) -> void:
	print("  %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		fails += 1
