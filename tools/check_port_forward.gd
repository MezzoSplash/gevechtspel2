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
	var add_ms := 0
	var ip := "203.0.113.9"
	var added: Array[int] = []
	var removed: Array[int] = []
	var leases: Array[int] = []

	func valid() -> bool:
		if slow_ms > 0:
			OS.delay_msec(slow_ms)
		return allow

	func add(port: int, _proto: String, lease: int) -> bool:
		if add_ms > 0:
			OS.delay_msec(add_ms)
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
	# Netjes afsluiten: geen testnodes of threads achterlaten bij het stoppen.
	for c in get_children():
		remove_child(c)
		c.free()
	await get_tree().process_frame
	await get_tree().process_frame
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


## Het echte pad: main._close_ports() roept close() aan terwijl de thread nog mapt. De node mag zich
## pas daarna opruimen, en de poorten moeten weg zijn - ook al opende de thread ze na de close.
func _test_close_while_opening() -> void:
	var fake := FakeGateway.new()
	fake.slow_ms = 200
	fake.add_ms = 150 # de thread is nog bezig met mappen als main al stopt
	var fwd := _new_forward()
	fwd.open_async(7777, fake)
	_ok(not fwd.is_open(), "meteen na het starten staat er nog niets open")
	# precies wat main.gd _close_ports doet: alleen close(), geen queue_free
	fwd.close()
	var freed := false
	# Headless draait geen vaste 60 fps: wacht op tijd, niet op een aantal frames.
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if not is_instance_valid(fwd):
			freed = true
			break
	_ok(freed, "de node ruimt zichzelf op nadat de thread klaar is")
	_ok(fake.added.size() >= 2, "de thread had de poorten inmiddels geopend (%s)" % str(fake.added))
	_ok(fake.removed.size() == fake.added.size(),
		"alles wat de thread opende, is weer dicht (%s open, %s dicht)" % [str(fake.added), str(fake.removed)])
	_ok(fake.removed.has(7777) and fake.removed.has(7778), "beide poorten zijn opgeruimd")


## Zolang wij host zijn moet de lease vernieuwd worden, en dat mag de main thread niet ophouden: de
## router-call van 150 ms per poort hoort in een thread te zitten.
func _test_renew() -> void:
	var fake := FakeGateway.new()
	var fwd := _new_forward()
	fwd.open_async(7777, fake)
	await fwd.wait_result()
	fake.add_ms = 150 # een router die traag antwoordt
	var before := fake.added.size()
	var t := Time.get_ticks_msec()
	fwd._process(PortForward.RENEW_S + 0.1)
	var spent := Time.get_ticks_msec() - t
	_ok(spent < 60, "de vernieuwing blokkeert de main thread niet (%d ms)" % spent)
	var renew_deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < renew_deadline:
		await get_tree().process_frame
		if fake.added.size() >= before + 2:
			break
	_ok(fake.added.size() == before + 2, "na %d s wordt de lease van beide poorten vernieuwd (%d -> %d)" % [int(PortForward.RENEW_S), before, fake.added.size()])
	_ok(not fake.leases.is_empty() and fake.leases.back() == PortForward.LEASE_S, "de vernieuwing gebruikt dezelfde lease")
	fwd.close()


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
