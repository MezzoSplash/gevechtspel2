class_name NetGuard
extends RefCounted
## Begrenzing per publiek IP-adres: hooguit MAX_PER_IP gelijktijdige verbindingen vanaf één adres, en
## een cooldown voor een adres dat te vaak achter elkaar probeert. De beslissing en de boekhouding zijn
## pure logica (geen netwerk), zodat tools/check_ip_limit.gd beide richtingen kan bewijzen: een normale
## speler komt binnen, een flooder niet.
##
## Alleen publieke adressen worden begrensd. LAN (10/8, 172.16/12, 192.168/16), loopback, link-local
## en de Tailscale-range (100.64.0.0/10) blijven vrij: vrienden in één huis of een groep in de loods
## achter één router delen één publiek adres en moeten samen kunnen spelen. Wat overblijft is het
## publieke internet, en daar is een handvol verbindingen per adres ruim genoeg.

const MAX_PER_IP := 4
const MAX_ATTEMPTS := 12       ## zoveel pogingen binnen het venster mag een publiek adres doen
const WINDOW_S := 60.0         ## het venster waarin die pogingen tellen
const COOLDOWN_S := 120.0      ## na een overtreding is het adres dit lang geweigerd
const MAX_TRACKED_IPS := 512   ## zoveel adressen onthouden we; daar boven ruimen we oude op


## Adressen die nooit begrensd worden: LAN, loopback, link-local, Tailscale en de eigen machine.
static func is_private(ip: String) -> bool:
	var a := ip.strip_edges().to_lower()
	if a.begins_with("[") and a.ends_with("]"):
		a = a.substr(1, a.length() - 2)
	if a == "" or a == "local" or a == "unknown":
		return true
	if a == "::1" or a.begins_with("fe80:") or a.begins_with("fc") or a.begins_with("fd"):
		return true
	if a.contains(":"):
		return false # een publiek IPv6-adres
	var parts := a.split(".")
	if parts.size() != 4:
		return true # geen bruikbaar adres: niet op begrenzen gokken
	var o0 := int(parts[0])
	var o1 := int(parts[1])
	if o0 == 10 or o0 == 127:
		return true
	if o0 == 192 and o1 == 168:
		return true
	if o0 == 172 and o1 >= 16 and o1 <= 31:
		return true
	if o0 == 100 and o1 >= 64 and o1 <= 127:
		return true # 100.64.0.0/10: Tailscale / carrier-grade NAT
	if o0 == 169 and o1 == 254:
		return true # link-local
	return false


## "" = je mag binnen; anders de reden die in server.log komt.
## live: { ip: aantal nu verbonden }, attempts: { ip: Array van tijden },
## blocks: { ip: unix-tijd tot wanneer geweigerd }, now: unix-tijd.
static func reason_to_refuse(ip: String, live: Dictionary, attempts: Dictionary, blocks: Dictionary, now: float) -> String:
	if is_private(ip):
		return ""
	var until := float(blocks.get(ip, 0.0))
	if until > now:
		return "te veel pogingen vanaf dit adres (nog %ds)" % int(ceil(until - now))
	if int(live.get(ip, 0)) >= MAX_PER_IP:
		return "te veel gelijktijdige verbindingen vanaf dit adres (max %d)" % MAX_PER_IP
	return ""


## Houdt de pogingen per adres bij binnen `window` (standaard WINDOW_S), gooit oudere weg zodat het
## woordenboek niet groeit, en zet bij de zoveelste poging een blokkade tot COOLDOWN_S vanaf nu.
## `window` is een parameter en geen constante zodat een twee-processencheck op een drukke machine een
## ruimer venster kan zetten; de server gebruikt altijd WINDOW_S.
static func note_attempt(ip: String, attempts: Dictionary, blocks: Dictionary, now: float, window := WINDOW_S) -> void:
	if is_private(ip):
		return
	var until := float(blocks.get(ip, 0.0))
	if until > 0.0:
		if until <= now:
			blocks.erase(ip)
		else:
			return # al geblokkeerd: geen nieuwe pogingen bijhouden
	var kept: Array = []
	for t in attempts.get(ip, []):
		if now - float(t) <= window:
			kept.append(float(t))
	kept.append(now)
	if kept.size() >= MAX_ATTEMPTS:
		blocks[ip] = now + COOLDOWN_S
		kept = [] # de teller begint opnieuw na de blokkade
	attempts[ip] = kept
	if attempts.size() + blocks.size() > MAX_TRACKED_IPS:
		prune(attempts, blocks, now, window)


## Het telvenster voor de twee-processencheck (`GSP_IP_LIMIT_TEST_WINDOW`). Nooit kleiner dan
## WINDOW_S: een kleiner venster zou de limiet versoepelen in plaats van de test alleen meer tijd te
## geven aan een drukke machine. Leeg of ongeldig laat WINDOW_S staan.
static func window_from(value: String) -> float:
	if not value.is_valid_float() or float(value) <= 0.0:
		return WINDOW_S
	return maxf(WINDOW_S, float(value))


## Een verdeelde flood laat het woordenboek groeien met elk nieuw adres. Boven MAX_TRACKED_IPS gaat
## weg wat niet meer meetelt: een adres zonder recente poging en een blokkade die is afgelopen.
static func prune(attempts: Dictionary, blocks: Dictionary, now: float, window := WINDOW_S) -> void:
	for ip in blocks.keys():
		if float(blocks[ip]) <= now:
			blocks.erase(ip)
	for ip in attempts.keys():
		var list: Array = attempts[ip]
		if list.is_empty() or now - float(list[list.size() - 1]) > window:
			attempts.erase(ip)


## Een geaccepteerde join: het adres van deze peer vastleggen, zodat leave niet hoeft op te zoeken wat
## er na een disconnect niet meer is, en de teller van dat adres omhoog.
static func note_join(id: int, ip: String, live: Dictionary, by_peer: Dictionary) -> void:
	by_peer[id] = ip
	live[ip] = int(live.get(ip, 0)) + 1


## Een leave: alleen aftrekken als deze peer bij een geaccepteerde join hoorde. Een geweigerde peer
## komt hier ook langs (peer_disconnected), en die mag de teller van een ander niet verlagen — dat was
## een bypass: blijven verbinden en zo weer slots vrijmaken. Geeft het adres terug ("" als onbekend).
static func note_leave(id: int, live: Dictionary, by_peer: Dictionary) -> String:
	if not by_peer.has(id):
		return ""
	var ip: String = str(by_peer[id])
	by_peer.erase(id)
	var n := int(live.get(ip, 0)) - 1
	if n <= 0:
		live.erase(ip)
	else:
		live[ip] = n
	return ip


## Alleen het adres zonder poort, zodat twee poorten van dezelfde host één adres zijn. Een IPv6-adres
## heeft zelf dubbele punten; daar is alleen een cijfergroep na de laatste dubbele punt een poort.
static func ip_of(addr: String) -> String:
	var a := addr.strip_edges()
	if a.count(":") > 1:
		var tail := a.substr(a.rfind(":") + 1)
		if tail.is_valid_int() and a.count(":") > 2:
			a = a.substr(0, a.rfind(":"))
		return a
	var i := a.rfind(":")
	return a.substr(0, i) if i > 0 else a
