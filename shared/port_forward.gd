class_name PortForward
extends Node
## #425: opent de poorten van het spel op de router via UPnP, zodat een vriend kan joinen zonder zelf
## iets te forwarden. Werkt alleen als de router UPnP toestaat; lukt het niet, dan zegt de hostregel
## eerlijk wat je moet forwarden.
##
## De netwerkkant zit achter een klein poortje (`Gateway`): de check injecteert een nep-router, zodat
## hij zonder echte router kan bewijzen dat de poorten gemapt en weer verwijderd worden. De echte
## gateway wikkelt Godot's UPNP/UPNPDevice in.
##
## Ontdekken en mappen blokkeren (SSDP plus een HTTP-post naar de router, samen tot ~1,5 s), dus dat
## gebeurt in een thread: het spel blijft draaien en de hostregel zegt eerst "Opening router ports...".
## Stopt de host voordat de thread klaar is, dan ruimt de thread zelf op wat hij net opende.
##
## Elke mapping krijgt een lease van een uur die we zolang wij host zijn vernieuwen, zodat een crash
## niets permanent open laat. Bij het sluiten van het venster of het stoppen van de host gaan ze dicht.
##
## Poorten: het spel zelf op P, en de statusquery op P + 1 (ServerQuery). Beide UDP.
const PROTO := "UDP"
const DESC := "Gevechtspel"
const DISCOVER_MS := 1500 # lang genoeg voor SSDP, kort genoeg voor de thread
const LEASE_S := 3600 # de router laat een mapping vanzelf vallen als wij hem niet vernieuwen
const RENEW_S := 600.0 # ruim binnen de lease, ook als een vernieuwing een keer mislukt

## Klaar met openen (of met opruimen na een vroege stop). De hostregel luistert hierop.
signal finished(result: Dictionary)


## De router zoals wij hem gebruiken. De nep-versie in de check erft hiervan en overschrijft wat hij
## nodig heeft.
class Gateway:
	extends RefCounted

	func valid() -> bool:
		return false

	func add(_port: int, _proto: String, _lease: int) -> bool:
		return false

	func remove(_port: int, _proto: String) -> void:
		pass

	func external_ip() -> String:
		return ""


## De echte gateway: Godot's UPNP. `discover()` doet SSDP met een korte timeout; mislukt dat, dan is er
## geen bruikbare router en blijft alles dicht.
class UpnpGateway:
	extends Gateway

	var _upnp: UPNP
	var _device: UPNPDevice

	func _init() -> void:
		_upnp = UPNP.new()
		if _upnp.discover(DISCOVER_MS, 2, "IPv4") != UPNP.UPNP_RESULT_SUCCESS:
			_upnp = null
			return
		_device = _upnp.get_gateway()

	func valid() -> bool:
		return _upnp != null and _device != null and _device.is_valid_gateway()

	func add(port: int, proto: String, lease: int) -> bool:
		if not valid():
			return false
		var err := _device.add_port_mapping(port, port, DESC, proto, lease)
		return err == UPNP.UPNP_RESULT_SUCCESS

	func remove(port: int, proto: String) -> void:
		if _device == null:
			return
		_device.delete_port_mapping(port, proto)

	func external_ip() -> String:
		if _upnp == null:
			return ""
		return String(_upnp.query_external_address())


## Welke poorten horen bij een host op `port`: het spel en de statusquery.
static func ports_for(port: int) -> Array[int]:
	return [port, port + Game.QUERY_PORT_OFFSET]


## Op een dedicated server draait de host op een machine met echte forwarding (Homelab); daar hoeft
## niets aan de router te gebeuren, en UPnP zou daar alleen ruis geven.
static func wants_upnp(dedicated: bool, port: int) -> bool:
	return not dedicated and port > 0


## De melding die de speler te zien krijgt. Kort, in het Engels zoals de rest van de UI.
static func status_text(result: Dictionary) -> String:
	if bool(result.get("ok", false)):
		var ip := String(result.get("ip", ""))
		var where := (" at %s:%d" % [ip, int(result.get("port", 0))]) if ip != "" else ""
		return "Router opened UDP %d and %d%s. Friends can join without forwarding." % [
			int(result.get("port", 0)), int(result.get("status_port", 0)), where
		]
	if String(result.get("reason", "")) == "partial":
		return "Router opened only part of the ports. Forward UDP %d and %d yourself." % [
			int(result.get("port", 0)), int(result.get("status_port", 0))
		]
	return "This router does not allow UPnP. Forward UDP %d and %d, or play on the LAN." % [
		int(result.get("port", 0)), int(result.get("status_port", 0))
	]


var _gw: Gateway
var _ports: Array[int] = []
var _opening := false
var _gen := 0 # elke open/close telt op; een oude thread ziet dat hij niet meer mag
var _thread: Thread
var _renew_in := RENEW_S
var _pending_port := 0
var _last_result := {} # laatste uitkomst, zodat de check erop kan wachten


## Start het openen in een thread. `gw` is alleen voor de check; zonder gateway ontdekt de thread zelf
## de router. Geeft meteen terug; het resultaat komt via `finished`.
func open_async(port: int, gw: Gateway = null) -> void:
	_ports = ports_for(port)
	_pending_port = port
	_opening = true
	_gen += 1
	var gen := _gen
	var use_gw := gw
	var ports := _ports.duplicate()
	_thread = Thread.new()
	_thread.start(func() -> void: _work(gen, use_gw, ports))


## Wat de thread doet: router zoeken, poorten mappen, resultaat terug op de main thread.
func _work(gen: int, use_gw: Gateway, ports: Array) -> void:
	var gw: Gateway = use_gw if use_gw != null else UpnpGateway.new()
	var opened: Array[int] = []
	if gw.valid():
		for p in ports:
			if gw.add(int(p), PROTO, LEASE_S):
				opened.append(int(p))
	var ip := gw.external_ip() if not opened.is_empty() else ""
	call_deferred("_apply", gen, gw, opened, ip, ports.duplicate())


## Op de main thread: als de host intussen gestopt is (gen verlopen), meteen weer dicht.
func _apply(gen: int, gw: Gateway, opened: Array, ip: String, ports: Array) -> void:
	_reap_thread()
	var status_port := _pending_port + Game.QUERY_PORT_OFFSET
	if gen != _gen:
		# Gestopt terwijl de thread bezig was: niets open laten staan.
		for p in opened:
			gw.remove(int(p), PROTO)
		_opening = false
		_last_result = {"ok": false, "reason": "closed", "port": _pending_port, "status_port": status_port, "ip": ""}
		finished.emit(_last_result)
		return
	_gw = gw
	_ports.assign(ports)
	_opening = false
	_renew_in = RENEW_S
	var result := {"port": _pending_port, "status_port": status_port, "ok": false, "reason": "no_gateway", "ip": ""}
	if not _ports.is_empty() and opened.size() == _ports.size():
		result["ok"] = true
		result["reason"] = "ok"
		result["ip"] = ip
	elif not opened.is_empty():
		result["reason"] = "partial"
		result["ip"] = ip
	_last_result = result
	finished.emit(result)


func _reap_thread() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	_thread = null


## Sluit de poorten weer. Mag tijdens het openen: de thread ruimt dan zelf op wat hij maakte.
func close() -> void:
	_gen += 1
	_pending_port = 0
	if _gw != null:
		for p in _ports:
			_gw.remove(p, PROTO)
		_gw = null
	_ports.clear()
	if not _opening:
		_reap_thread()


## Vernieuwt de lease zolang wij host zijn, zodat de mapping niet na een uur verdwijnt.
func _process(delta: float) -> void:
	if _gw == null or _ports.is_empty():
		return
	_renew_in -= delta
	if _renew_in > 0.0:
		return
	_renew_in = RENEW_S
	for p in _ports:
		_gw.add(p, PROTO, LEASE_S)


## Venster dicht of het spel stopt: de mappings horen niet te blijven staan.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		close()


func is_open() -> bool:
	return _gw != null and not _ports.is_empty()


## Voor de check: wachten tot de thread klaar is en het laatste resultaat teruggeven.
func wait_result(timeout_s := 5.0) -> Dictionary:
	var deadline := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while _opening and Time.get_ticks_msec() < deadline:
		OS.delay_msec(5)
	# De thread post zijn uitslag met call_deferred; één frame later is hij toegepast.
	await get_tree().process_frame
	await get_tree().process_frame
	return _last_result.duplicate()
