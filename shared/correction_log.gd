class_name CorrectionLog
extends RefCounted
## #457/#141: begrenst wat een geweigerde positieclaim aan server.log mag kosten.
##
## Een valsspeler kan vier correcties per seconde per peer uitlokken. Elke correctie direct loggen is
## dan een logflood, precies wat #460 voor loadouts oploste. Hier hetzelfde patroon: de eerste
## correctie van een peer komt er direct in, daarna hooguit één samenvattingsregel per peer per
## WINDOW_MS, en wat er dan nog openstaat gaat bij leave mee. De teller telt alles; alleen de regels
## zijn begrensd.

const WINDOW_MS := 30000 # ms tussen twee regels voor dezelfde peer

## peer -> {"since": ms van de laatste regel, "count": sinds die regel, "max": grootste afstand,
## "total": alle correcties van deze peer}
static var _state: Dictionary = {}


## Eén verzonden correctie. Geeft de regel die geprint moet worden, of "" als hij in de samenvatting
## valt. De eerste correctie van een peer geeft meteen een regel.
static func note(peer: int, metres: float, now_ms: int) -> String:
	if _state.size() > 64: # vergeten peers geven we hun regel terug, zoals #460
		_state.clear()
	var s: Dictionary = _state.get(peer, {})
	if s.is_empty():
		_state[peer] = {"since": now_ms, "count": 0, "max": metres, "total": 1}
		return NetLog.correction_line(peer, metres)
	s["count"] = int(s["count"]) + 1
	s["total"] = int(s["total"]) + 1
	s["max"] = maxf(float(s["max"]), metres)
	_state[peer] = s
	if now_ms - int(s["since"]) >= WINDOW_MS:
		var line := NetLog.correction_summary(peer, int(s["count"]), float(s["max"]), WINDOW_MS / 1000)
		_state[peer] = {"since": now_ms, "count": 0, "max": 0.0, "total": int(s["total"])}
		return line
	return ""


## Wat er voor deze peer nog openstaat, als één regel (of "" als er niets openstaat). Bij leave.
static func flush(peer: int, now_ms := -1) -> String:
	var s: Dictionary = _state.get(peer, {})
	_state.erase(peer)
	if s.is_empty() or int(s["count"]) <= 0:
		return ""
	return NetLog.correction_summary(peer, int(s["count"]), float(s["max"]), WINDOW_MS / 1000)


## Hoeveel correcties er voor deze peer geteld zijn (voor een check; de regels zijn begrensd, de
## teller niet).
static func counted(peer: int) -> int:
	var s: Dictionary = _state.get(peer, {})
	return int(s.get("total", 0))


static func reset() -> void:
	_state.clear()
