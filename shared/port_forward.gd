class_name PortForward
extends RefCounted
## #425: opent de poorten van het spel op de router via UPnP, zodat een vriend kan joinen zonder zelf
## iets te forwarden. Werkt alleen als de router UPnP toestaat; lukt het niet, dan zegt de hostregel
## eerlijk wat je moet forwarden.
##
## De netwerkkant zit achter een klein poortje (`Gateway`): de check injecteert een nep-router, zodat
## hij zonder echte router kan bewijzen dat de poorten gemapt en weer verwijderd worden. De echte
## gateway wikkelt Godot's UPNP/UPNPDevice in.
##
## Poorten: het spel zelf op P, en de statusquery op P + 1 (ServerQuery). Beide UDP.
const PROTO := "UDP"
const DESC := "Gevechtspel"
const DISCOVER_MS := 1500 # lang genoeg voor SSDP, kort genoeg om niet als hang te voelen


## De router zoals wij hem gebruiken. Een nep-versie in de check erft hier niet van, hij heeft
## dezelfde methodes (duck typing) - daarom roept de rest van deze klasse alles via `call`.
class Gateway:
	extends RefCounted

	func valid() -> bool:
		return false

	func add(_port: int, _proto: String) -> bool:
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

	func add(port: int, proto: String) -> bool:
		if not valid():
			return false
		# Levensduur 0 = tot de router herstart; wij ruimen zelf op bij het stoppen.
		var err := _device.add_port_mapping(port, port, DESC, proto, 0)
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


## Opent de poorten. `gw` is alleen voor de check; zonder gateway ontdekt hij de router zelf.
func open(port: int, gw: Gateway = null) -> Dictionary:
	if _gw == null:
		_gw = gw if gw != null else UpnpGateway.new()
	_ports = ports_for(port)
	var result := {"port": port, "status_port": port + Game.QUERY_PORT_OFFSET, "ok": false, "reason": "no_gateway", "ip": ""}
	if not _gw.valid():
		return result
	var opened := 0
	for p in _ports:
		if _gw.add(p, PROTO):
			opened += 1
	result["ok"] = opened == _ports.size()
	result["reason"] = "ok" if result["ok"] else ("partial" if opened > 0 else "no_gateway")
	if opened > 0:
		result["ip"] = _gw.external_ip()
	return result


## Sluit de poorten weer. Aanroepen als de host stopt of terug naar het menu gaat.
func close() -> void:
	if _gw == null:
		return
	for p in _ports:
		_gw.remove(p, PROTO)
	_ports.clear()
	_gw = null


func is_open() -> bool:
	return not _ports.is_empty()
