class_name ClaimMeter
extends RefCounted
## #141: how much distance the server ACCEPTED for a peer. The correction log says what the server
## refused; this says what it believed, which is the number that matters for a speedhack — a flood of
## claims that produces no correction at all is fine only if the server's own copy barely moved.
##
## One counter per peer, printed at leave next to the correction summary, so `net_claim.sh` can hold
## "accepted metres" against `cap × time` instead of guessing from correction counts.

## peer -> {"h": m, "v": m, "t0": ms van de eerste geaccepteerde claim, "t1": ms van de laatste,
## "cap": hoogste claim_h_cap() in het venster}. Serverklok, geen clienttijd: het venster is precies
## van de eerste tot de laatste claim die de server aannam.
static var _metres: Dictionary = {}


static func note(peer: int, h: float, v: float, now_ms: int, cap: float) -> void:
	if _metres.size() > 64:
		_metres.clear()
	var e: Dictionary = _metres.get(peer, {"h": 0.0, "v": 0.0, "t0": now_ms, "t1": now_ms, "cap": cap, "n": 0})
	e["h"] = float(e["h"]) + maxf(h, 0.0)
	e["v"] = float(e["v"]) + maxf(v, 0.0)
	# Only a claim that moved something counts: after the flood the client stands still and keeps
	# claiming 0 m, which would stretch the server window and loosen the bound.
	if maxf(h, 0.0) + maxf(v, 0.0) > 0.005:
		if int(e["n"]) == 0:
			e["t0"] = now_ms # the window starts at the first claim that actually moved
		e["t1"] = now_ms
		e["n"] = int(e["n"]) + 1
	e["cap"] = maxf(float(e["cap"]), cap)
	_metres[peer] = e


## The total for this peer, and forget it (the peer left).
static func take(peer: int) -> Dictionary:
	var e: Dictionary = _metres.get(peer, {})
	_metres.erase(peer)
	return e


static func reset() -> void:
	_metres.clear()
