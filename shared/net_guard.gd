class_name NetGuard
extends RefCounted
## Begrenzing per IP-adres: hooguit MAX_PER_IP gelijktijdige verbindingen vanaf één adres, en een
## korte cooldown voor een adres dat te vaak achter elkaar probeert. De beslissing zelf is pure logica
## (geen netwerk), zodat een check beide richtingen kan bewijzen: een normale speler komt binnen, een
## flooder niet.

const MAX_PER_IP := 2
const MAX_ATTEMPTS := 6        ## zoveel pogingen binnen het venster mag een adres doen
const WINDOW_S := 60.0         ## het venster waarin die pogingen tellen
const COOLDOWN_S := 120.0      ## daarna is het adres dit lang geweigerd


## "" = je mag binnen; anders de reden die in server.log komt.
## live: { ip: aantal nu verbonden }, attempts: { ip: Array van tijden }, now: unix-tijd.
static func reason_to_refuse(ip: String, live: Dictionary, attempts: Dictionary, now: float) -> String:
	var recent: Array = []
	for t in attempts.get(ip, []):
		if now - float(t) <= COOLDOWN_S:
			recent.append(float(t))
	if recent.size() >= MAX_ATTEMPTS:
		return "te veel pogingen vanaf dit adres (%d in %ds)" % [recent.size(), int(WINDOW_S)]
	if int(live.get(ip, 0)) >= MAX_PER_IP:
		return "te veel gelijktijdige verbindingen vanaf dit adres (max %d)" % MAX_PER_IP
	return ""


## Houdt de pogingen per adres bij en gooit oude weg, zodat het woordenboek niet groeit.
static func note_attempt(ip: String, attempts: Dictionary, now: float) -> void:
	var list: Array = attempts.get(ip, [])
	list.append(now)
	var kept: Array = []
	for t in list:
		if now - float(t) <= COOLDOWN_S:
			kept.append(float(t))
	attempts[ip] = kept


## Alleen het adres zonder poort, zodat twee poorten van dezelfde host één adres zijn.
static func ip_of(addr: String) -> String:
	var i := addr.rfind(":")
	return addr.substr(0, i) if i > 0 else addr
