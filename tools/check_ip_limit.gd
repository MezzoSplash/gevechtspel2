extends SceneTree
## Chekt de begrenzing per publiek IP: een normale speler komt binnen, een flooder en de vijfde
## gelijktijdige verbinding vanaf hetzelfde publieke adres niet, en LAN/tailnet wordt nooit geweigerd.
## Beide richtingen, zonder netwerk; de boekhouding (join/leave) doet NetGuard, zodat een lek in de
## teller hier te zien is.
##
## Start met: godot --headless --path . -s tools/check_ip_limit.gd

var fails := 0
var checks := 0


func _ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  PASS ", what)
	else:
		fails += 1
		print("  FAIL ", what)


## Eén join zoals main.gd die doet: poging tellen, beslissen, en bij acceptatie boekhouden.
func _join(id: int, ip: String, live: Dictionary, attempts: Dictionary, blocks: Dictionary, by_peer: Dictionary, now: float) -> String:
	NetGuard.note_attempt(ip, attempts, blocks, now)
	var reason := NetGuard.reason_to_refuse(ip, live, attempts, blocks, now)
	if reason == "":
		NetGuard.note_join(id, ip, live, by_peer)
	return reason


func _init() -> void:
	var live := {}
	var attempts := {}
	var blocks := {}
	var by_peer := {}
	var now := 1000.0
	var ip := "203.0.113.7"

	# 1. Een normale speler komt binnen, en zijn leave zet de teller terug op 0.
	_ok(_join(10, ip, live, attempts, blocks, by_peer, now) == "", "de eerste speler van een publiek adres mag binnen")
	_ok(int(live.get(ip, 0)) == 1, "de teller staat op 1")
	NetGuard.note_leave(10, live, by_peer)
	_ok(int(live.get(ip, 0)) == 0 and not live.has(ip), "leave zet de teller terug op 0 en ruimt het adres op")

	# 2. Het adres van de join telt, niet een tweede opzoeking bij leave: ook als de peer-adres bij
	#    het weggaan "unknown" is, zakt de teller netjes.
	_join(11, ip, live, attempts, blocks, by_peer, now)
	_ok(NetGuard.note_leave(11, live, by_peer) == ip, "leave gebruikt het bij de join opgeslagen adres")
	_ok(int(live.get(ip, 0)) == 0, "join → leave laat de teller op 0, ook zonder peer-adres bij leave")
	_ok(not by_peer.has(11), "en de peer is uit de boekhouding")

	# 3. Een geweigerde peer die disconnect, verlaagt de teller niet (de bypass van de review).
	#    Verse boekhouding: de twee joins hierboven telden al als poging.
	live = {}
	attempts = {}
	blocks = {}
	by_peer = {}
	for i in NetGuard.MAX_PER_IP:
		_join(20 + i, ip, live, attempts, blocks, by_peer, now)
	_ok(int(live.get(ip, 0)) == NetGuard.MAX_PER_IP, "%d spelers vanaf één publiek adres zitten erin" % NetGuard.MAX_PER_IP)
	var fifth := _join(30, ip, live, attempts, blocks, by_peer, now)
	_ok(fifth.contains("gelijktijdige"), "de %de gelijktijdige verbinding wordt geweigerd" % (NetGuard.MAX_PER_IP + 1))
	NetGuard.note_leave(30, live, by_peer) # de geweigerde peer disconnect
	_ok(int(live.get(ip, 0)) == NetGuard.MAX_PER_IP, "de leave van die geweigerde peer laat de teller staan")
	_ok(not by_peer.has(30), "en zet hem niet in de boekhouding")
	var again := _join(31, ip, live, attempts, blocks, by_peer, now)
	_ok(again != "", "opnieuw verbinden levert dus geen vrij slot op")
	for i in NetGuard.MAX_PER_IP:
		NetGuard.note_leave(20 + i, live, by_peer)
	_ok(int(live.get(ip, 0)) == 0, "als alle vier netjes weggaan, staat de teller weer op 0")

	# 4. Het venster: MAX_ATTEMPTS pogingen verspreid over iets meer dan WINDOW_S blokkeren niet,
	#    dezelfde hoeveelheid binnen WINDOW_S wel.
	var n := NetGuard.MAX_ATTEMPTS
	var spread_a := {}
	var spread_b := {}
	var spread_live := {}
	var t := 2000.0
	var spread_step := (NetGuard.WINDOW_S * 1.05) / float(n - 1) # net over het venster heen
	for i in n:
		NetGuard.note_attempt("198.51.100.9", spread_a, spread_b, t + float(i) * spread_step)
	_ok(NetGuard.reason_to_refuse("198.51.100.9", spread_live, spread_a, spread_b, t + NetGuard.WINDOW_S * 1.1) == "",
		"%d pogingen verspreid over %ds blokkeren niet" % [n, int(NetGuard.WINDOW_S * 1.05)])
	var burst_a := {}
	var burst_b := {}
	for i in n:
		NetGuard.note_attempt("198.51.100.11", burst_a, burst_b, t + float(i) * (NetGuard.WINDOW_S * 0.98 / float(n - 1)))
	var flood := NetGuard.reason_to_refuse("198.51.100.11", spread_live, burst_a, burst_b, t + NetGuard.WINDOW_S)
	print("  ", flood)
	_ok(flood.contains("pogingen"), "%d pogingen binnen %ds blokkeren wel" % [n, int(NetGuard.WINDOW_S)])
	_ok(NetGuard.reason_to_refuse("198.51.100.12", spread_live, burst_a, burst_b, t + NetGuard.WINDOW_S) == "",
		"een ander adres heeft daar geen last van")

	# 5. De cooldown is echt: de blokkade duurt COOLDOWN_S vanaf de overtreding, ook als de oude
	#    pogingen allang uit het venster zijn.
	_ok(NetGuard.reason_to_refuse("198.51.100.11", spread_live, burst_a, burst_b, t + 60.0 + NetGuard.COOLDOWN_S - 5.0) != "",
		"vlak voor het einde van de cooldown is het adres nog geweigerd")
	_ok(NetGuard.reason_to_refuse("198.51.100.11", spread_live, burst_a, burst_b, t + 60.0 + NetGuard.COOLDOWN_S + 1.0) == "",
		"na COOLDOWN_S mag het adres het weer proberen")

	# 5b. De vensterparameter: het netwerkcheck-script mag op de testserver een ruimer venster zetten.
	#     Zonder parameter blijft het venster WINDOW_S.
	var wide_a := {}
	var wide_b := {}
	for i in n:
		NetGuard.note_attempt("198.51.100.21", wide_a, wide_b, t + float(i) * 50.0, 600.0) # 550 s totaal
	_ok(NetGuard.reason_to_refuse("198.51.100.21", {}, wide_a, wide_b, t + 560.0) != "",
		"met venster 600 s tellen pogingen die buiten 60 s vallen wel mee")
	var narrow_a := {}
	var narrow_b := {}
	for i in n:
		NetGuard.note_attempt("198.51.100.22", narrow_a, narrow_b, t + float(i) * 50.0)
	_ok(NetGuard.reason_to_refuse("198.51.100.22", {}, narrow_a, narrow_b, t + 700.0) == "",
		"met het standaardvenster blokkeren diezelfde pogingen niet")
	_ok(NetGuard.reason_to_refuse("198.51.100.9", spread_live, spread_a, spread_b, t + NetGuard.WINDOW_S * 1.1) == "",
		"zonder parameter blijft het venster op WINDOW_S")

	# 5c. De omgevingshaak van de netwerkcheck mag het venster alleen ruimer maken, nooit kleiner.
	_ok(NetGuard.window_from("") == NetGuard.WINDOW_S, "geen env-waarde laat het venster op WINDOW_S")
	_ok(NetGuard.window_from("kapot") == NetGuard.WINDOW_S, "een ongeldige env-waarde laat WINDOW_S staan")
	_ok(NetGuard.window_from("0") == NetGuard.WINDOW_S, "nul laat WINDOW_S staan")
	_ok(NetGuard.window_from("5") == NetGuard.WINDOW_S, "een kleiner venster wordt op WINDOW_S geklemd")
	_ok(NetGuard.window_from("600") == 600.0, "een ruimer venster wordt overgenomen (600 s)")

	# 6. LAN, loopback, link-local en tailnet worden nooit begrensd, ook niet met tien verbindingen.
	for local_ip in ["127.0.0.1", "192.168.1.40", "10.0.0.7", "172.20.3.4", "100.101.7.2", "169.254.1.1",
			"::1", "fe80::1", "fd7a:115c:a1e0::1", "local", "unknown"]:
		var llive := {}
		var latt := {}
		var lblk := {}
		var lby := {}
		var refused := ""
		for i in 10:
			refused = _join(100 + i, local_ip, llive, latt, lblk, lby, now)
		_ok(refused == "" and not lblk.has(local_ip), "%s wordt nooit geweigerd (10 verbindingen)" % local_ip)
	_ok(not NetGuard.is_private("203.0.113.7") and not NetGuard.is_private("8.8.8.8"), "een publiek adres is niet privé")

	# 7. Het adres zonder poort: twee poorten van dezelfde host zijn één adres.
	_ok(NetGuard.ip_of("203.0.113.7:51234") == "203.0.113.7", "het adres gaat zonder poort")
	_ok(NetGuard.ip_of("local") == "local", "en local blijft local")
	_ok(NetGuard.ip_of("::1") == "::1", "een IPv6-loopback wordt niet als poort gelezen")

	# 8. Een verdeelde flood blaast het woordenboek niet op: boven MAX_TRACKED_IPS gaan adressen
	#    zonder recente poging en afgelopen blokkades weg.
	var many_a := {}
	var many_b := {}
	for i in NetGuard.MAX_TRACKED_IPS + 50:
		many_a["198.18.%d.%d" % [i / 256, i % 256]] = [3000.0] # oude poging, ruim buiten het venster
	many_b["198.19.0.1"] = 3400.0 # afgelopen blokkade
	NetGuard.note_attempt("203.0.113.44", many_a, many_b, 5000.0)
	_ok(many_a.size() <= 2 and many_b.is_empty(), "boven MAX_TRACKED_IPS verdwijnen oude adressen en blokkades")

	print("--- ip limit check: %d checks, %d failures ---" % [checks, fails])
	print("IP LIMIT CHECK: %s" % ("OK" if fails == 0 else "FAILED"))
	quit(0 if fails == 0 else 1)
