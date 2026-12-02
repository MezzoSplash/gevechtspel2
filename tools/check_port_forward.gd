extends Node
## Check voor #425: de UPnP-poortmap. Geen router nodig: de check injecteert een nep-gateway en kijkt
## wat er gemapt en weer verwijderd wordt, plus de teksten die de speler te zien krijgt.
##
## Wat het bewijst:
## 1. het spel opent altijd zijn eigen poort en de statusquery (+1), met een lease;
## 2. op een dedicated server of zonder poort gebeurt er niets;
## 3. met een router die UPnP toestaat gaan beide poorten open en noemt de tekst het IP en de poort;
## 4. zonder UPnP blijft alles dicht en zegt de tekst wat je moet forwarden;
## 5. bij een halve map zegt de tekst dat je de rest zelf moet forwarden;
## 6. stoppen sluit beide poorten weer;
## 7. het openen gebeurt in een thread en de host mag intussen stoppen: wat de thread dan opende gaat
##    meteen weer dicht;
## 8. de lease wordt vernieuwd zolang wij host zijn;
## 9. bij het sluiten van het venster of het stoppen van het spel gaan de poorten dicht.
const FAIL_LIMIT := 40

var failures := 0
var checks := 0
var failures_shown := 0


## Een nep-router: houdt bij wat er gevraagd wordt en wat hij toestaat.
class FakeGateway:
	extends PortForward.Gateway

	var allow := true
	var accept_only_first := false
	var slow_ms := 0
	var ip := "203.0.113.9"
	var added: Array[int] = []
	var removed: Array[int] = []
	var leases: Array[int] = []

	func valid() -> bool:
		if slow_ms > 0:
			OS.delay_msec(slow_ms)
		return allow

	func add(port: int, _proto: String, lease: int) -> bool:
		if not allow:
			return false
		if accept_only_first and not added.is_empty():
			return false
		added.append(port)
		leases.append(lease)
		return true

	func remove(port: int, _proto: String) -> void:
		removed.append(port)

	func external_ip() -> String:
		return ip


func _ready() -> void:
	_test_ports()
	await _test_open_close()
	await _test_no_gateway()
	await _test_partial()
	await _test_close_while_opening()
	await _test_renew()
	await _test_quit_closes()
	print("PORT FORWARD CHECK: %s (%d failures, %d checks)" % ["OK" if failures == 0 else "FAIL", failures, checks])
	get_tree().quit(0 if failures == 0 else 1)


func _ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  PASS ", what)
		return
	failures += 1
	if failures_shown < FAIL_LIMIT:
		failures_shown += 1
		print("  FAIL ", what)


func _new_forward() -> PortForward:
	var fwd := PortForward.new()
	fwd.name = "PortForward"
	add_child(fwd)
	return fwd


func _test_ports() -> void:
	var ports := PortForward.ports_for(7777)
	_ok(ports.size() == 2 and ports[0] == 7777 and ports[1] == 7778,
		"het spel opent de spelpoort en de statuspoort (%s)" % str(ports))
	_ok(PortForward.wants_upnp(false, 7777), "een listen host probeert UPnP")
	_ok(not PortForward.wants_upnp(true, 7777), "op een dedicated server niet")
	_ok(not PortForward.wants_upnp(false, 0), "zonder poort niet")


func _test_open_close() -> void:
	var fake := FakeGateway.new()
	var fwd := _new_forward()
	fwd.open_async(7777, fake)
	var result: Dictionary = await fwd.wait_result()
	_ok(bool(result["ok"]), "beide poorten openen lukt")
	_ok(fake.added == [7777, 7778], "de gateway kreeg beide poorten (%s)" % str(fake.added))
	_ok(fake.leases.size() == 2 and fake.leases[0] == PortForward.LEASE_S,
		"de mappings krijgen een lease van %d s (%s)" % [PortForward.LEASE_S, str(fake.leases)])
	_ok(String(result["ip"]) == fake.ip, "het externe IP komt mee (%s)" % String(result["ip"]))
	var text := PortForward.status_text(result)
	_ok(text.contains("7777") and text.contains("7778"), "de tekst noemt beide poorten (%s)" % text)
	_ok(text.contains(fake.ip), "de tekst noemt het IP waar vrienden kunnen joinen")
	_ok(fwd.is_open(), "de map staat open")

	fwd.close()
	_ok(fake.removed == [7777, 7778], "stoppen sluit beide poorten weer (%s)" % str(fake.removed))
	_ok(not fwd.is_open(), "na stoppen staat er niets meer open")
	fwd.queue_free()


func _test_no_gateway() -> void:
	var fake := FakeGateway.new()
	fake.allow = false
	var fwd := _new_forward()
	fwd.open_async(7777, fake)
	var result: Dictionary = await fwd.wait_result()
	_ok(not bool(result["ok"]), "zonder UPnP gaat er niets open")
	_ok(String(result["reason"]) == "no_gateway", "de reden is no_gateway")
	_ok(fake.added.is_empty(), "de gateway is niets gevraagd")
	var text := PortForward.status_text(result)
	_ok(text.contains("7777") and text.contains("7778"), "de fallback noemt de poorten die je zelf moet forwarden (%s)" % text)
	_ok(text.to_lower().contains("forward"), "de fallback zegt wat je moet doen")
	fwd.queue_free()


func _test_partial() -> void:
	var fake := FakeGateway.new()
	fake.accept_only_first = true
	var fwd := _new_forward()
	fwd.open_async(7777, fake)
	var result: Dictionary = await fwd.wait_result()
	_ok(not bool(result["ok"]), "een halve map telt niet als gelukt")
	_ok(String(result["reason"]) == "partial", "de reden is partial")
	var text := PortForward.status_text(result)
	_ok(text.contains("Forward UDP 7777 and 7778"), "de tekst zegt dat je de rest zelf moet forwarden (%s)" % text)
	fwd.close()
	_ok(fake.removed.has(7777), "wat wel open stond, gaat ook dicht")
	fwd.queue_free()


## De host stopt terwijl de router nog gezocht wordt: wat de thread opende mag niet blijven staan.
func _test_close_while_opening() -> void:
	var fake := FakeGateway.new()
	fake.slow_ms = 300
	var fwd := _new_forward()
	fwd.open_async(7777, fake)
	_ok(not fwd.is_open(), "meteen na het starten staat er nog niets open")
	fwd.close() # nog voordat de thread klaar is
	var result: Dictionary = await fwd.wait_result()
	_ok(String(result["reason"]) == "closed", "de uitslag is closed (%s)" % String(result["reason"]))
	_ok(fake.removed.size() == fake.added.size(),
		"alles wat de thread opende, is weer dicht (%s open, %s dicht)" % [str(fake.added), str(fake.removed)])
	_ok(fake.removed.has(7777) and fake.removed.has(7778), "beide poorten zijn opgeruimd")
	_ok(not fwd.is_open(), "de map staat na deze race dicht")
	fwd.queue_free()


## Zolang wij host zijn moet de lease vernieuwd worden, anders valt de mapping na een uur weg.
func _test_renew() -> void:
	var fake := FakeGateway.new()
	var fwd := _new_forward()
	fwd.open_async(7777, fake)
	await fwd.wait_result()
	var before := fake.added.size()
	fwd._process(PortForward.RENEW_S + 0.1)
	_ok(fake.added.size() == before + 2, "na %d s wordt de lease van beide poorten vernieuwd (%d -> %d)" % [int(PortForward.RENEW_S), before, fake.added.size()])
	_ok(not fake.leases.is_empty() and fake.leases.back() == PortForward.LEASE_S, "de vernieuwing gebruikt dezelfde lease")
	fwd.close()
	fwd.queue_free()


## Venster dicht of get_tree().quit(): de mappings gaan dicht in plaats van een uur te blijven staan.
func _test_quit_closes() -> void:
	var fake := FakeGateway.new()
	var fwd := _new_forward()
	fwd.open_async(7777, fake)
	await fwd.wait_result()
	_ok(fwd.is_open(), "de map staat open voor de quit-test")
	fwd.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_ok(fake.removed.has(7777) and fake.removed.has(7778), "bij het sluiten van het venster gaan beide poorten dicht")
	_ok(not fwd.is_open(), "en de map staat daarna dicht")
	fwd.queue_free()
