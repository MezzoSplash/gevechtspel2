class_name NetLog
extends RefCounted
## De regels die in server.log komen voor verbindingen: join, leave en weigeringen.
##
## Eén vorm voor alles, zodat een aanval of een join-flood in een logbestand te zien is:
##   [net] 2026-12-03T14:02:11Z join peer=4 addr=203.0.113.7:51234 build=0.6.6 protocol=0.5.24
## Een regel per gebeurtenis, geen JSON: server.log wordt met de hand en met grep gelezen.


## Tijd in UTC, seconden nauwkeurig: genoeg om een reeks pogingen te herkennen.
static func stamp(unix_time := -1.0) -> String:
	var t := unix_time if unix_time >= 0.0 else Time.get_unix_time_from_system()
	var d := Time.get_datetime_dict_from_unix_time(int(t))
	return "%04d-%02d-%02dT%02d:%02d:%02dZ" % [d.year, d.month, d.day, d.hour, d.minute, d.second]


static func join_line(peer_id: int, addr: String, build: String, protocol: String) -> String:
	return "[net] %s join peer=%d addr=%s build=%s protocol=%s" % [stamp(), peer_id, addr, build, protocol]


static func leave_line(peer_id: int, addr: String, seconds: float, name: String) -> String:
	return "[net] %s leave peer=%d addr=%s after=%ds name=%s" % [stamp(), peer_id, addr, int(round(seconds)), name]


## Waarom een verbinding geweigerd werd: version mismatch, fout wachtwoord, flood, of geen level gehaald.
static func reject_line(peer_id: int, addr: String, reason: String) -> String:
	return "[net] %s reject peer=%d addr=%s reason=%s" % [stamp(), peer_id, addr, reason]


## De duur van een verbinding in hele seconden, uit de tijd dat hij begon.
static func duration_s(started_at: float, now := -1.0) -> float:
	var t := now if now >= 0.0 else Time.get_unix_time_from_system()
	return maxf(0.0, t - started_at)
