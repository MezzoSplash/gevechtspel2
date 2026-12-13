class_name MasterList
extends RefCounted
## #425 route 2: de serverlijst van de master, als pure logica (geen sockets, de tijd komt van buiten),
## zodat tools/check_master.gd elke regel met een eigen klok kan bewijzen.
##
## Een server meldt zich elke HEARTBEAT_S aan. Na elke aanmelding vraagt de master hem zelf om zijn
## info (UDP, game port + 1, zoals het menu doet). Pas als dat antwoord komt, staat hij in de lijst:
## zo kan niemand een adres aanmelden waar geen server draait, en een host achter een dichte router
## verschijnt niet als een rij die nooit antwoordt. Zonder aanmelding binnen TTL_S valt hij eruit.

const HEARTBEAT_S := 45.0
const TTL_S := 120.0
## Zo veel servers mag één adres tegelijk aanmelden (een loods met een paar servers, geen vloed).
const MAX_PER_IP := 4
const MAX_SERVERS := 256
## Zo veel aanvragen per minuut mag één publiek adres doen; LAN en loopback tellen niet mee.
const RATE_PER_MIN := 60

## "ip:port" (zoals spelers het zien) -> {ip, port, reach, seen, asked, verified, info}
## `reach` is waar de master zelf de info-query heen stuurt: het bronadres van de aanmelding. Dat
## verschilt van `ip` als de master een LAN-bron vervangt door zijn publieke adres (--public-ip).
var entries := {}
var _hits := {} # ip -> Array[float]: tijden van aanvragen in de laatste minuut


func count_for(ip: String) -> int:
	var n := 0
	for k in entries:
		if str(entries[k].ip) == ip:
			n += 1
	return n


## "" = aangemeld (of hartslag ververst); anders de reden voor het log en het antwoord.
func announce(ip: String, port: int, reach: String, now: float) -> String:
	if port <= 0 or port >= 65535:
		return "bad port %d" % port
	var key := "%s:%d" % [ip, port]
	if entries.has(key):
		entries[key].seen = now
		entries[key].reach = reach
		return ""
	if count_for(ip) >= MAX_PER_IP:
		return "too many servers from %s" % ip
	if entries.size() >= MAX_SERVERS:
		return "the list is full"
	entries[key] = {"ip": ip, "port": port, "reach": reach, "seen": now, "asked": -1.0, "verified": false, "info": {}}
	return ""


## De servers die de master nu moet bevragen: aangemeld sinds de laatste vraag. Zet `asked` op nu.
func to_verify(now: float) -> Array:
	var out: Array = []
	for k in entries:
		var e: Dictionary = entries[k]
		if float(e.asked) < float(e.seen):
			e.asked = now
			out.append(k)
	return out


## Antwoord op de info-query: alleen een object met een protocolversie telt als server.
func on_info(key: String, info: Variant) -> bool:
	if not entries.has(key) or typeof(info) != TYPE_DICTIONARY or not (info as Dictionary).has("v"):
		return false
	var d := info as Dictionary
	entries[key].verified = true
	entries[key].info = {
		"n": MasterLink.clean_label(d.get("name", "Server")),
		"v": str(d.get("v", "")).left(16),
		"b": str(d.get("build", "")).left(24),
	}
	return true


func prune(now: float) -> void:
	for k in entries.keys():
		if now - float(entries[k].seen) > TTL_S:
			entries.erase(k)
	for ip in _hits.keys():
		var keep: Array = (_hits[ip] as Array).filter(func(t: float) -> bool: return now - t < 60.0)
		if keep.is_empty():
			_hits.erase(ip)
		else:
			_hits[ip] = keep


## Gecontroleerde servers, op adres gesorteerd: [{"a", "n", "v", "b"}].
func listing() -> Array:
	var keys := entries.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		var e: Dictionary = entries[k]
		if e.verified:
			var row := {"a": k}
			row.merge(e.info)
			out.append(row)
	return out


## Telt een aanvraag. false = dit adres vraagt te vaak (LAN en loopback nooit).
func allow(ip: String, now: float) -> bool:
	if NetGuard.is_private(ip):
		return true
	var hits: Array = _hits.get(ip, [])
	hits = hits.filter(func(t: float) -> bool: return now - t < 60.0)
	if hits.size() >= RATE_PER_MIN:
		_hits[ip] = hits
		return false
	hits.append(now)
	_hits[ip] = hits
	return true
