class_name MasterServer
extends Node
## #425 route 2: de master server. Start met `-- --master [--master-port 7790] [--public-ip A.B.C.D]`,
## hetzelfde project en dezelfde binary als het spel, zonder map, menu of match.
##
## Servers melden zich aan over TCP (MasterLink), de master controleert ze zelf met de bestaande
## info-query (UDP, game port + 1) en geeft spelers de lijst van servers die antwoordden. De lijst zelf
## is MasterList (pure logica); deze node doet alleen de sockets.
##
## --public-ip: een server op hetzelfde LAN als de master (zoals de officiële server, die naast de
## master draait) meldt zich aan vanaf een LAN- of loopbackadres. Dat adres is buiten het huis
## onbereikbaar, dus de master zet er dan zijn publieke adres voor in de lijst. De controle-query gaat
## wel naar het echte bronadres.

const MAX_CONNS := 64
const MAX_CONNS_PER_IP := 8

var port := MasterLink.DEFAULT_PORT
var public_ip := ""
var list := MasterList.new()
## Extra verzoeken (op naam van `op`): Callable(req: Dictionary, ip: String) -> Dictionary. #426 hangt
## hier de ranglijsten aan, zodat deze node over sockets blijft gaan.
var handlers := {}
## #426: de online ranglijsten. Hier bewaard, want de handlers houden het object zelf niet vast.
var board: MasterBoard

var _tcp: TCPServer
var _udp: PacketPeerUDP
var _conns: Array = [] # {peer: StreamPeerTCP, ip, buf, t, done}
var _asking := {} # "ip:qport" -> lijstsleutel, voor de antwoorden op de info-query


## Vanuit Main._ready: true als dit proces de master is (dan start er geen spel).
static func maybe_run(main: Node, args: Dictionary) -> bool:
	if not bool(args.get("master", false)):
		return false
	var s := MasterServer.new()
	s.name = "MasterServer"
	s.port = int(args.get("master_port", MasterLink.DEFAULT_PORT))
	s.public_ip = str(args.get("public_ip", ""))
	main.add_child(s)
	s.board = MasterBoard.new()
	s.board.register(s)
	if not s.start():
		main.get_tree().quit(1)
	Engine.max_fps = 30 # een lijst bijhouden hoeft geen 60 frames per seconde
	DisplayServer.window_set_title("Gevechtspel master :%d" % s.port)
	return true


func start() -> bool:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tcp = TCPServer.new()
	var err := _tcp.listen(port)
	if err != OK:
		printerr("MASTER: could not listen on TCP %d (err %d)" % [port, err])
		return false
	_udp = PacketPeerUDP.new()
	if _udp.bind(0) != OK:
		printerr("MASTER: no UDP socket for the server checks")
		return false
	print("MASTER: listening on TCP port %d (protocol %s)%s" % [port, MasterLink.PROTO,
		", public address %s" % public_ip if public_ip != "" else ""])
	return true


func now_s() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _process(_delta: float) -> void:
	if _tcp == null:
		return
	var now := now_s()
	_accept()
	_tick_conns(now)
	_tick_verify(now)
	list.prune(now)


func _accept() -> void:
	while _tcp.is_connection_available():
		var peer := _tcp.take_connection()
		var ip := peer.get_connected_host()
		var same := _conns.filter(func(c: Dictionary) -> bool: return c.ip == ip).size()
		if _conns.size() >= MAX_CONNS or same >= MAX_CONNS_PER_IP:
			peer.disconnect_from_host()
			continue
		peer.set_no_delay(true)
		_conns.append({"peer": peer, "ip": ip, "buf": PackedByteArray(), "t": Time.get_ticks_msec(), "done": false})


func _tick_conns(now: float) -> void:
	var keep: Array = []
	for c in _conns:
		var peer: StreamPeerTCP = c.peer
		peer.poll()
		var open := peer.get_status() == StreamPeerTCP.STATUS_CONNECTED
		var late := Time.get_ticks_msec() - int(c.t) > MasterLink.TIMEOUT_MS
		if not open or late:
			peer.disconnect_from_host()
			continue
		if not c.done:
			_read(c, now)
		keep.append(c)
	_conns = keep


func _read(c: Dictionary, now: float) -> void:
	var peer: StreamPeerTCP = c.peer
	var n := peer.get_available_bytes()
	if n > 0:
		var got: Array = peer.get_partial_data(mini(n, MasterLink.MAX_FRAME + 4))
		if int(got[0]) == OK:
			var b: PackedByteArray = c.buf # een kopie: daarna terugzetten
			b.append_array(got[1])
			c.buf = b
	var res := MasterLink.decode(c.buf)
	if int(res[0]) == 0:
		return
	c.done = true
	var reply: Dictionary
	if int(res[0]) < 0:
		reply = {"ok": false, "err": "bad frame"}
	elif not list.allow(str(c.ip), now):
		reply = {"ok": false, "err": "slow down"}
	else:
		reply = handle(res[1], str(c.ip), now)
	peer.put_data(MasterLink.encode(reply))
	# De client sluit na het antwoord; doet hij dat niet, dan ruimt de time-out hem op.


## Eén verzoek. Publiek voor de check: die roept hem aan zonder socket.
func handle(req: Dictionary, ip: String, now: float) -> Dictionary:
	if str(req.get("p", "")) != MasterLink.PROTO:
		return {"ok": false, "err": "protocol %s expected" % MasterLink.PROTO}
	var op := str(req.get("op", ""))
	match op:
		"announce":
			var listed := ip
			if public_ip != "" and NetGuard.is_private(ip):
				listed = public_ip
			var why := list.announce(listed, int(req.get("port", 0)), ip, now)
			if why != "":
				print("MASTER: refused %s: %s" % [ip, why])
				return {"ok": false, "err": why}
			return {"ok": true, "heartbeat": MasterList.HEARTBEAT_S}
		"list":
			return {"ok": true, "servers": list.listing()}
	if handlers.has(op):
		return (handlers[op] as Callable).call(req, ip)
	return {"ok": false, "err": "unknown op"}


## Bevraagt nieuw aangemelde servers met de info-query en leest de antwoorden.
func _tick_verify(now: float) -> void:
	for key in list.to_verify(now):
		var e: Dictionary = list.entries[key]
		var qport := int(e.port) + Game.QUERY_PORT_OFFSET
		_asking["%s:%d" % [e.reach, qport]] = key
		_udp.set_dest_address(str(e.reach), qport)
		_udp.put_packet(ServerQuery.MAGIC.to_utf8_buffer())
	while _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet()
		var from := "%s:%d" % [_udp.get_packet_ip(), _udp.get_packet_port()]
		if pkt.size() > ServerQuery.MAX_REPLY or not _asking.has(from):
			continue
		var key: String = _asking[from]
		_asking.erase(from)
		var was: bool = list.entries.has(key) and list.entries[key].verified
		if list.on_info(key, JSON.parse_string(pkt.get_string_from_utf8())) and not was:
			print("MASTER: listed %s (%s)" % [key, list.entries[key].info.n])
