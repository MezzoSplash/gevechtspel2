extends SceneTree
## Chekt de begrenzing per IP: een normale speler komt binnen, een flooder en een derde verbinding
## vanaf hetzelfde adres niet. Beide richtingen, zonder netwerk.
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


func _init() -> void:
	var live := {}
	var attempts := {}
	var now := 1000.0

	# Een normale speler komt binnen.
	NetGuard.note_attempt("203.0.113.7", attempts, now)
	_ok(NetGuard.reason_to_refuse("203.0.113.7", live, attempts, now) == "", "de eerste speler van een adres mag binnen")
	live["203.0.113.7"] = 1
	NetGuard.note_attempt("203.0.113.7", attempts, now)
	_ok(NetGuard.reason_to_refuse("203.0.113.7", live, attempts, now) == "", "en een tweede verbinding vanaf hetzelfde adres ook")
	live["203.0.113.7"] = 2
	NetGuard.note_attempt("203.0.113.7", attempts, now)
	var third := NetGuard.reason_to_refuse("203.0.113.7", live, attempts, now)
	print("  ", third)
	_ok(third.contains("gelijktijdige"), "een derde gelijktijdige verbinding wordt geweigerd")

	# Een flooder: te veel pogingen binnen het venster, ook als er geen slot bezet is.
	var flood := {}
	var flood_live := {}
	for i in 6:
		NetGuard.note_attempt("198.51.100.9", flood, now + float(i))
	var reason := NetGuard.reason_to_refuse("198.51.100.9", flood_live, flood, now + 10.0)
	print("  ", reason)
	_ok(reason.contains("pogingen"), "een adres met zes pogingen in een minuut wordt geweigerd")
	_ok(NetGuard.reason_to_refuse("198.51.100.10", flood_live, flood, now + 10.0) == "", "een ander adres heeft daar geen last van")

	# De cooldown loopt af: oude pogingen tellen niet meer mee.
	_ok(NetGuard.reason_to_refuse("198.51.100.9", flood_live, flood, now + 200.0) == "",
		"na de cooldown mag dat adres het weer proberen")
	_ok(NetGuard.reason_to_refuse("203.0.113.7", live, attempts, now) != "", "de gelijktijdige limiet blijft wel staan")

	# Het adres zonder poort: twee poorten van dezelfde host zijn één adres.
	_ok(NetGuard.ip_of("203.0.113.7:51234") == "203.0.113.7", "het adres gaat zonder poort")
	_ok(NetGuard.ip_of("local") == "local", "en local blijft local")

	print("--- ip limit check: %d checks, %d failures ---" % [checks, fails])
	print("IP LIMIT CHECK: %s" % ("OK" if fails == 0 else "FAILED"))
	quit(0 if fails == 0 else 1)
