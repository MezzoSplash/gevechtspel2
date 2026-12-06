class_name ClaimMeter
extends RefCounted
## #141: how much distance the server ACCEPTED for a peer. The correction log says what the server
## refused; this says what it believed, which is the number that matters for a speedhack — a flood of
## claims that produces no correction at all is fine only if the server's own copy barely moved.
##
## One counter per peer, printed at leave next to the correction summary, so `net_claim.sh` can hold
## "accepted metres" against `cap × time` instead of guessing from correction counts.

static var _metres: Dictionary = {}


static func note(peer: int, h: float, v: float) -> void:
	if _metres.size() > 64:
		_metres.clear()
	var e: Vector2 = _metres.get(peer, Vector2.ZERO)
	_metres[peer] = Vector2(e.x + maxf(h, 0.0), e.y + maxf(v, 0.0))


## The total for this peer, and forget it (the peer left).
static func take(peer: int) -> Vector2:
	var m: Vector2 = _metres.get(peer, Vector2.ZERO)
	_metres.erase(peer)
	return m


static func reset() -> void:
	_metres.clear()
