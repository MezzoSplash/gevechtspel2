class_name NetLog
extends RefCounted
## De regels die in server.log komen voor verbindingen: join, leave en weigeringen.
##
## Eén vorm voor alles, zodat een aanval of een join-flood in een logbestand te zien is:
##   [net] 2026-12-03T14:02:11Z join peer=4 addr=203.0.113.7:51234 build=0.6.6 protocol=0.5.24
## Een regel per gebeurtenis, geen JSON: server.log wordt met de hand en met grep gelezen.


## Een veld dat de client aanleverde mag nooit een tweede regel of een nep-veld maken: geen
## controltekens, geen spaties of '=' (die zouden key=value breken), en afgekapt op 32 tekens.
static func safe(value: String, max_len := 32) -> String:
	var out := ""
	for i in value.length():
		var c := value.unicode_at(i)
		if c < 0x20 or c == 0x7f:
			continue                      # \n, \r, \t en alle andere controltekens
		if c == 32 or c == 61:            # spatie en '='
			out += "_"
			continue
		out += String.chr(c)
	return out.substr(0, max_len)


## Tijd in UTC, seconden nauwkeurig: genoeg om een reeks pogingen te herkennen.
static func stamp(unix_time := -1.0) -> String:
	var t := unix_time if unix_time >= 0.0 else Time.get_unix_time_from_system()
	var d := Time.get_datetime_dict_from_unix_time(int(t))
	return "%04d-%02d-%02dT%02d:%02d:%02dZ" % [d.year, d.month, d.day, d.hour, d.minute, d.second]


static func join_line(peer_id: int, addr: String, build: String, protocol: String, clients := 0) -> String:
	return "[net] %s join peer=%d addr=%s build=%s protocol=%s clients=%d" % [
		stamp(), peer_id, safe(addr, 48), safe(build, 16), safe(protocol, 16), clients]


static func leave_line(peer_id: int, addr: String, seconds: float, name: String) -> String:
	return "[net] %s leave peer=%d addr=%s after=%ds name=%s" % [
		stamp(), peer_id, safe(addr, 48), int(round(seconds)), safe(name, 32)]


## Waarom een verbinding geweigerd werd: version mismatch, fout wachtwoord, flood, of geen level gehaald.
## De reden stellen we zelf samen, dus die gaat er onbewerkt in; alleen velden van de client saneren we.
static func reject_line(peer_id: int, addr: String, reason: String) -> String:
	return "[net] %s reject peer=%d addr=%s reason=%s" % [stamp(), peer_id, safe(addr, 48), reason]


## Een correctie: de server weigerde een claim en stuurt de client zijn eigen copy terug. De eerste
## direct, daarna als samenvatting door CorrectionLog (logflood, zie #460).
static func correction_line(peer_id: int, metres: float) -> String:
	return "[net] %s correction peer=%d dist=%.1fm first=1" % [stamp(), peer_id, metres]


## De samenvatting: K correcties sinds de laatste regel voor deze peer, en de grootste afstand.
static func correction_summary(peer_id: int, count: int, max_dist: float, window_s: int) -> String:
	return "[net] %s correction peer=%d count=%d max_dist=%.1fm window=%ds" % [
		stamp(), peer_id, count, max_dist, window_s]


## #141: hoeveel afstand de server voor deze peer heeft geaccepteerd (zie ClaimMeter). Bij leave, naast
## de correctie-samenvatting, zodat een netcheck "bewogen meters" tegen `cap × tijd` kan leggen.
static func claim_accepted_line(peer_id: int, h: float, v: float, secs: float, cap: float, n: int, ms: int) -> String:
	return "[net] %s claim_accepted peer=%d h=%.1f v=%.1f secs=%.2f ms=%d cap=%.2f n=%d" % [stamp(), peer_id, h, v, secs, ms, cap, n]


## De duur van een verbinding in hele seconden, uit de tijd dat hij begon.
static func duration_s(started_at: float, now := -1.0) -> float:
	var t := now if now >= 0.0 else Time.get_unix_time_from_system()
	return maxf(0.0, t - started_at)
