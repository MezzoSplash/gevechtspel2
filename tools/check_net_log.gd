extends SceneTree
## Chekt de regels die in server.log komen: een normale verbinding levert join en leave met peer, adres
## en duur; een weigering levert een reject-regel met de reden. Beide richtingen, zonder netwerk.
##
## Start met: godot --headless --path . -s tools/check_net_log.gd

var fails := 0
var checks := 0


func _ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  PASS ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _init() -> void:
	# Een normale speler komt binnen: join met tijd, peer, adres, build en protocol.
	var join := NetLog.join_line(4, "203.0.113.7:51234", "0.6.6", "0.5.24")
	print("  ", join)
	_ok(join.begins_with("[net] "), "de regel begint met [net] en de tijd")
	_ok(" join " in join, "het is een join-regel")
	_ok("peer=4" in join, "met het peer-id")
	_ok("addr=203.0.113.7:51234" in join, "met het adres en de poort")
	_ok("build=0.6.6" in join and "protocol=0.5.24" in join, "met build en protocol")
	_ok(join.find("Z join") > 0, "de tijd staat in UTC achter een T")

	# En gaat weer weg: leave met de duur van de verbinding.
	var leave := NetLog.leave_line(4, "203.0.113.7:51234", 93.4, "Gianni")
	print("  ", leave)
	_ok(" leave " in leave and "after=93s" in leave, "leave met de duur in seconden")
	_ok("name=Gianni" in leave, "en de naam erbij")

	# Een aanvaller wordt geweigerd, met de reden.
	var reject := NetLog.reject_line(9, "198.51.100.9:40000", "version mismatch: theirs 0.5.20, ours 0.5.24")
	print("  ", reject)
	_ok(" reject " in reject and "peer=9" in reject, "reject met het peer-id")
	_ok("reason=version mismatch" in reject, "en de reden")

	# De duur wordt nooit negatief, ook niet als de klok terugspringt.
	_ok(NetLog.duration_s(1000.0, 1005.0) == 5.0, "de duur is het verschil tussen twee tijdstippen")
	_ok(NetLog.duration_s(1005.0, 1000.0) == 0.0, "en nooit negatief")

	# Een kwaadaardige naam mag geen tweede regel maken: log-injectie.
	var evil := NetLog.leave_line(7, "198.51.100.7:50000", 5.0, "x\n[net] 2026-01-01T00:00:00Z join peer=1")
	print("  ", evil)
	_ok(evil.count("\n") == 0, "een naam met een newline levert precies één regel")
	_ok(not evil.contains("join peer=1"), "en geen nep-regel erin")
	_ok(NetLog.safe("a b=c\td") == "a_b_cd", "spaties en = worden _, controltekens vallen weg (%s)" % NetLog.safe("a b=c\td"))
	_ok(NetLog.safe("abcdefghij".repeat(10)).length() == 32, "lange invoer wordt op 32 tekens afgekapt")

	print("--- netlog check: %d checks, %d failures ---" % [checks, fails])
	print("NET LOG CHECK: %s" % ("OK" if fails == 0 else "FAILED"))
	quit(0 if fails == 0 else 1)
