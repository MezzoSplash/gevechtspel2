class_name MasterClient
extends Node
## #425 route 2: de spelkant van de master server (Game.master). Twee taken:
## - `request()`: één verzoek, het antwoord komt in een Callable (een leeg Dictionary als de master
##   niet antwoordt). Het menu vraagt zo de serverlijst op, #426 de ranglijsten.
## - de hartslag: zolang dit proces een server is die in de lijst wil, meldt hij zich elke
##   MasterList.HEARTBEAT_S aan. Een dedicated server wil dat standaard (uit met --private), een host
##   in het menu alleen met het vinkje "List online" (Game.host_public).
## Niets blokkeert: verbinden, schrijven en lezen gebeuren per frame in _process.

## "" = geen master (alles stil). --master-server host:port vervangt het standaardadres.
var address := MasterLink.DEFAULT_ADDRESS
var announce_dedicated := true
var _jobs: Array = [] # {req, cb, host, port, resolve, peer, sent, buf, t}
var _beat_left := 0.0
var _last_beat := "" # wat de laatste hartslag opleverde, zodat het log niet elke 45 s herhaalt


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func configure(args: Dictionary) -> void:
	var m := str(args.get("master_server", ""))
	if m != "":
		address = "" if m == "none" else m
	announce_dedicated = not bool(args.get("private", false))


func wants_listing() -> bool:
	if address == "" or Game.hosted_port <= 0 or not Game.is_networked() or not multiplayer.is_server():
		return false
	return announce_dedicated if Game.is_dedicated else Game.host_public


func request(req: Dictionary, cb: Callable) -> void:
	var parts := MasterLink.split_address(address)
	if parts.is_empty():
		cb.call_deferred({})
		return
	var r := req.duplicate()
	r["p"] = MasterLink.PROTO
	var job := {"req": r, "cb": cb, "host": str(parts[0]), "port": int(parts[1]), "resolve": -1,
		"peer": null, "sent": false, "buf": PackedByteArray(), "t": Time.get_ticks_msec()}
	if not str(parts[0]).is_valid_ip_address():
		job.resolve = IP.resolve_hostname_queue_item(str(parts[0]), IP.TYPE_IPV4)
	_jobs.append(job)


func _process(delta: float) -> void:
	_tick_beat(delta)
	var keep: Array = []
	for job in _jobs:
		var res: Variant = _step(job)
		if res == null:
			keep.append(job)
		else:
			if job.peer:
				(job.peer as StreamPeerTCP).disconnect_from_host()
			(job.cb as Callable).call(res)
	_jobs = keep


## null = nog bezig; anders het antwoord (leeg bij een fout of time-out).
func _step(job: Dictionary) -> Variant:
	if Time.get_ticks_msec() - int(job.t) > MasterLink.TIMEOUT_MS:
		return {}
	if int(job.resolve) >= 0:
		var st := IP.get_resolve_item_status(job.resolve)
		if st == IP.RESOLVER_STATUS_WAITING:
			return null
		var ip := IP.get_resolve_item_address(job.resolve) if st == IP.RESOLVER_STATUS_DONE else ""
		IP.erase_resolve_item(job.resolve)
		job.resolve = -1
		if ip == "":
			return {}
		job.host = ip
	if job.peer == null:
		var peer := StreamPeerTCP.new()
		if peer.connect_to_host(str(job.host), int(job.port)) != OK:
			return {}
		job.peer = peer
	var p: StreamPeerTCP = job.peer
	p.poll()
	match p.get_status():
		StreamPeerTCP.STATUS_CONNECTING:
			return null
		StreamPeerTCP.STATUS_CONNECTED:
			pass
		_:
			return {}
	if not job.sent:
		p.set_no_delay(true)
		p.put_data(MasterLink.encode(job.req))
		job.sent = true
	var n := p.get_available_bytes()
	if n > 0:
		var got: Array = p.get_partial_data(n)
		if int(got[0]) == OK:
			var b: PackedByteArray = job.buf # een kopie: daarna terugzetten
			b.append_array(got[1])
			job.buf = b
	var dec := MasterLink.decode(job.buf)
	if int(dec[0]) == 0:
		return null
	return dec[1] if int(dec[0]) > 0 else {}


func _tick_beat(delta: float) -> void:
	if not wants_listing():
		_beat_left = 0.0 # zodra we weer host zijn: meteen aanmelden
		return
	_beat_left -= delta
	if _beat_left > 0.0:
		return
	_beat_left = MasterList.HEARTBEAT_S
	request({"op": "announce", "port": Game.hosted_port}, _on_announced)


func _on_announced(reply: Dictionary) -> void:
	var state := "listed" if bool(reply.get("ok", false)) else str(reply.get("err", "no answer"))
	if state == _last_beat:
		return
	_last_beat = state
	if state == "listed":
		print("MASTER: announced to %s" % address)
	else:
		print("MASTER: announce to %s failed: %s" % [address, state])
