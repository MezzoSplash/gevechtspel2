extends Node
## #425 route 2: de master server in één proces. Bewijst:
## 1. frames: heen en terug, half binnen = wachten, te groot of geen object = kapot;
## 2. de lijst: aanmelden, pas na een info-antwoord zichtbaar, rommel als antwoord telt niet, MAX_PER_IP,
##    een slechte poort, wegvallen na TTL_S zonder hartslag, en een hartslag houdt hem erin;
## 3. de rate limit: een publiek adres wordt na RATE_PER_MIN afgeremd, LAN nooit;
## 4. handle(): verkeerd protocol, onbekende op, en --public-ip vervangt een LAN-bron (de controle
##    gaat wel naar de echte bron);
## 5. echt over sockets: een MasterClient meldt een nep-server aan, de master bevraagt hem over UDP en
##    de lijst geeft hem terug; een aanmelding zonder server erachter komt er niet in; een kapot frame
##    krijgt "bad frame"; een master die er niet is geeft binnen de time-out een leeg antwoord.
## tools/net_master.sh doet hetzelfde met echte processen en het menu.

var fails := 0
var checks := 0


func _ok(c: bool, msg: String) -> void:
	checks += 1
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	_test_frames()
	_test_list()
	_test_rate()
	_test_handle()
	await _test_sockets()
	print("MASTER CHECK: %s (%d failures, %d checks)" % ["OK" if fails == 0 else "FAIL", fails, checks])
	get_tree().quit(0 if fails == 0 else 1)


func _test_frames() -> void:
	var f := MasterLink.encode({"op": "list", "n": 3})
	var r := MasterLink.decode(f)
	_ok(int(r[0]) == f.size() and str(r[1].op) == "list", "a frame decodes to what was sent")
	_ok(int(MasterLink.decode(f.slice(0, f.size() - 2))[0]) == 0, "half a frame waits for the rest")
	var big := PackedByteArray([0, 0, 0, 0])
	big.encode_u32(0, MasterLink.MAX_FRAME + 1)
	_ok(int(MasterLink.decode(big)[0]) == -1, "a frame over MAX_FRAME is refused")
	var arr := PackedByteArray([0, 0, 0, 0])
	var body := "[1,2]".to_utf8_buffer()
	arr.encode_u32(0, body.size())
	arr.append_array(body)
	_ok(int(MasterLink.decode(arr)[0]) == -1, "a frame that is no JSON object is refused")
	_ok(MasterLink.split_address("1.2.3.4:7777") == ["1.2.3.4", 7777], "an address splits in host and port")
	_ok(MasterLink.split_address("1.2.3.4").is_empty() and MasterLink.split_address("x:99999").is_empty(), "no port or a bad port is no address")
	_ok(MasterLink.clean_label("  a\nb\u0007c  ") == "abc" and MasterLink.clean_label("") == "Server", "a server name loses control characters")
	_ok(MasterLink.clean_label("x".repeat(80)).length() == 32, "a server name is cut at 32 characters")


func _test_list() -> void:
	var l := MasterList.new()
	_ok(l.announce("8.8.8.8", 7777, "8.8.8.8", 0.0) == "", "a server can announce")
	_ok(l.listing().is_empty(), "not listed before it answers the info query")
	var ask := l.to_verify(1.0)
	_ok(ask == ["8.8.8.8:7777"], "the new server is asked for its info")
	_ok(l.to_verify(1.5).is_empty(), "asked once per announce, not every frame")
	_ok(not l.on_info("8.8.8.8:7777", ["junk"]) and not l.on_info("8.8.8.8:7777", {"map": "x"}), "an answer without a protocol version does not count")
	_ok(l.on_info("8.8.8.8:7777", {"v": "0.5.27", "build": "0.6.9", "name": "Loods\n"}), "a real info answer verifies it")
	var rows := l.listing()
	_ok(rows.size() == 1 and rows[0].a == "8.8.8.8:7777" and rows[0].n == "Loods" and rows[0].v == "0.5.27" and rows[0].b == "0.6.9", "listed with address, name, protocol and build")
	_ok(not l.on_info("9.9.9.9:1", {"v": "x"}), "an answer for a server that never announced is ignored")
	for p in [7779, 7781, 7783]:
		l.announce("8.8.8.8", p, "8.8.8.8", 2.0)
	_ok(l.announce("8.8.8.8", 7785, "8.8.8.8", 2.0) != "", "a fifth server from one address is refused (MAX_PER_IP %d)" % MasterList.MAX_PER_IP)
	_ok(l.announce("1.1.1.1", 0, "1.1.1.1", 2.0) != "" and l.announce("1.1.1.1", 65535, "1.1.1.1", 2.0) != "", "port 0 and 65535 (no query port) are refused")
	l.announce("8.8.8.8", 7777, "8.8.8.8", 100.0) # hartslag
	l.prune(2.0 + MasterList.TTL_S + 1.0)
	_ok(l.entries.has("8.8.8.8:7777") and not l.entries.has("8.8.8.8:7779"), "a heartbeat keeps a server, silence drops it after TTL")
	_ok(l.to_verify(200.0) == ["8.8.8.8:7777"], "a heartbeat asks for the info again")
	l.prune(100.0 + MasterList.TTL_S + 1.0)
	_ok(l.listing().is_empty(), "after TTL without a heartbeat the list is empty")


func _test_rate() -> void:
	var l := MasterList.new()
	var ok_n := 0
	for i in MasterList.RATE_PER_MIN + 5:
		if l.allow("8.8.4.4", 10.0):
			ok_n += 1
	_ok(ok_n == MasterList.RATE_PER_MIN, "a public address gets %d requests a minute (%d)" % [MasterList.RATE_PER_MIN, ok_n])
	_ok(l.allow("8.8.4.4", 71.0), "a minute later it may ask again")
	var lan := true
	for i in MasterList.RATE_PER_MIN * 2:
		lan = lan and l.allow("192.168.1.5", 10.0)
	_ok(lan, "LAN is never slowed down")


func _test_handle() -> void:
	var s := MasterServer.new()
	s.public_ip = "77.1.2.3"
	_ok(not bool(s.handle({"p": "GVM0", "op": "list"}, "8.8.8.8", 0.0).ok), "another protocol is refused")
	_ok(not bool(s.handle({"p": MasterLink.PROTO, "op": "nope"}, "8.8.8.8", 0.0).ok), "an unknown op is refused")
	var r := s.handle({"p": MasterLink.PROTO, "op": "announce", "port": 7777}, "127.0.0.1", 0.0)
	_ok(bool(r.ok) and s.list.entries.has("77.1.2.3:7777"), "--public-ip lists a loopback announcer under the public address")
	_ok(str(s.list.entries["77.1.2.3:7777"].reach) == "127.0.0.1", "... and checks it on the address it came from")
	s.handle({"p": MasterLink.PROTO, "op": "announce", "port": 7777}, "8.8.8.8", 0.0)
	_ok(s.list.entries.has("8.8.8.8:7777"), "a public announcer keeps its own address")
	s.free()


## Een nep-server: antwoordt op GVQ1 zoals ServerQuery.
var _fake: UDPServer


func _tick_fake() -> void:
	_fake.poll()
	while _fake.is_connection_available():
		var peer := _fake.take_connection()
		if peer.get_packet().get_string_from_utf8() == ServerQuery.MAGIC:
			peer.put_packet(JSON.stringify({"v": Game.NET_VERSION, "build": "test", "name": "Fake"}).to_utf8_buffer())


func _wait(cond: Callable, s: float) -> bool:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < end:
		if _fake:
			_tick_fake()
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _free_port() -> int:
	for i in 50:
		var p := 20000 + randi() % 30000
		var t := TCPServer.new()
		var u := PacketPeerUDP.new()
		var ok := t.listen(p, "127.0.0.1") == OK and u.bind(p + 1, "127.0.0.1") == OK
		t.stop()
		u.close()
		if ok:
			return p
	return 0


func _test_sockets() -> void:
	randomize()
	var mport := _free_port()
	var gport := _free_port()
	var master := MasterServer.new()
	master.port = mport
	add_child(master)
	_ok(master.start(), "the master listens on TCP %d" % mport)
	_fake = UDPServer.new()
	_ok(_fake.listen(gport + Game.QUERY_PORT_OFFSET, "127.0.0.1") == OK, "a fake server answers on UDP %d" % (gport + 1))
	var client := MasterClient.new()
	client.address = "127.0.0.1:%d" % mport
	add_child(client)
	var got := {}
	client.request({"op": "announce", "port": gport}, func(r: Dictionary) -> void: got["announce"] = r)
	await _wait(func() -> bool: return got.has("announce"), 3.0)
	_ok(bool(got.get("announce", {}).get("ok", false)), "the announce is accepted")
	client.request({"op": "announce", "port": gport + 10}, func(_r: Dictionary) -> void: got["ghost"] = true)
	var key := "127.0.0.1:%d" % gport
	var listed := await _wait(func() -> bool: return master.list.listing().any(func(e: Dictionary) -> bool: return e.a == key), 3.0)
	_ok(listed, "the master asked the fake server and listed it")
	client.request({"op": "list"}, func(r: Dictionary) -> void: got["list"] = r)
	await _wait(func() -> bool: return got.has("list"), 3.0)
	var servers: Array = got.get("list", {}).get("servers", [])
	_ok(servers.any(func(e: Dictionary) -> bool: return e.a == key and e.n == "Fake"), "the client gets it back in the list (%d servers)" % servers.size())
	_ok(not servers.any(func(e: Dictionary) -> bool: return e.a == "127.0.0.1:%d" % (gport + 10)), "an announce with no server behind it stays off the list")
	# Een kapot frame over een echte socket.
	var raw := StreamPeerTCP.new()
	raw.connect_to_host("127.0.0.1", mport)
	var bad := PackedByteArray([255, 255, 255, 255])
	var st := {"sent": false, "buf": PackedByteArray(), "reply": {}} # een lambda ziet alleen kopieën van lokale waarden
	await _wait(func() -> bool:
		raw.poll()
		if raw.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return false
		if not st.sent:
			raw.put_data(bad)
			st.sent = true
		var n := raw.get_available_bytes()
		if n > 0:
			var b: PackedByteArray = st.buf
			b.append_array(raw.get_data(n)[1])
			st.buf = b
		var d := MasterLink.decode(st.buf)
		if int(d[0]) > 0:
			st.reply = d[1]
			return true
		return false, 3.0)
	var reply: Dictionary = st.reply
	_ok(str(reply.get("err", "")) == "bad frame", "a broken frame gets \"bad frame\" (%s)" % str(reply))
	raw.disconnect_from_host()
	# Geen master: leeg antwoord binnen de time-out, geen hangende job.
	var nobody := MasterClient.new()
	nobody.address = "127.0.0.1:%d" % _free_port()
	add_child(nobody)
	var t0 := Time.get_ticks_msec()
	nobody.request({"op": "list"}, func(r: Dictionary) -> void: got["nobody"] = r)
	await _wait(func() -> bool: return got.has("nobody"), 7.0)
	_ok(got.has("nobody") and (got.nobody as Dictionary).is_empty(), "no master: an empty answer")
	_ok(Time.get_ticks_msec() - t0 <= MasterLink.TIMEOUT_MS + 500, "... within the timeout (%d ms)" % (Time.get_ticks_msec() - t0))
	var off := MasterClient.new()
	off.address = ""
	add_child(off)
	off.request({"op": "list"}, func(r: Dictionary) -> void: got["off"] = r)
	await _wait(func() -> bool: return got.has("off"), 1.0)
	_ok(got.has("off") and (got.off as Dictionary).is_empty(), "--master-server none: every request answers empty at once")
