extends "res://tools/_check_base.gd"
## #576: a refused connection is out of the server's peer list the moment it is cut off. It used to stay in
## until the goodbye was answered, and a broadcast in that time logged "Unable to send packet on channel …".
## A real server and two clients in this process; the refusal is MainNet's own (address over its limit).
##   godot --headless --path . res://tools/check_refused_peer.tscn   → "REFUSED PEER CHECK OK"


## The fields of Main that MainNet.on_peer_connected needs, and a broadcast to send.
class Room extends Node:
	var _addr_of_peer := {}
	var _attempts := {}
	var _blocks := {}
	var _live_per_ip := {}
	var _ip_of_peer := {}
	var _join_at := {}
	var _window_s := 60.0
	var _force_public_test := true
	var left: Array = []

	func _on_peer_disconnected(id: int) -> void:
		left.append(id)

	@rpc("authority", "call_remote", "reliable", 1)
	func hello() -> void:
		pass


var _rooms: Array[Room] = []


func _join(port: int) -> void:
	var branch := Node.new()
	add_child(branch)
	var api := SceneMultiplayer.new()
	get_tree().set_multiplayer(api, branch.get_path())
	var room := Room.new()
	room.name = "Room"
	branch.add_child(room)
	var link := ENetMultiplayerPeer.new()
	var err := link.create_server(port) if _rooms.is_empty() else link.create_client("127.0.0.1", port)
	_ok(err == OK, "peer %d of the check is up" % _rooms.size())
	api.multiplayer_peer = link
	api.peer_disconnected.connect(room._on_peer_disconnected)
	_rooms.append(room)


func _wait(done: Callable) -> void:
	for i in 300:
		if done.call():
			return
		await get_tree().process_frame


func _ready() -> void:
	var port := randi_range(20000, 30000)
	for i in 3:
		_join(port)
	var server := _rooms[0]
	await _wait(func() -> bool: return server.multiplayer.get_peers().size() == 2 and _rooms[1].multiplayer.get_peers().size() == 2)
	var stays := _rooms[1].multiplayer.get_unique_id()
	var id := _rooms[2].multiplayer.get_unique_id()
	_ok(server.multiplayer.get_peers().size() == 2, "two clients are connected")
	server.hello.rpc()
	server._live_per_ip[MainNet.TEST_PUBLIC_IP] = NetGuard.MAX_PER_IP
	MainNet.on_peer_connected(server, id)
	var link := server.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var half_gone := 0
	for i in 60:
		await get_tree().process_frame
		if server.multiplayer.get_peers().has(id) and link.get_peer(id).get_state() != ENetPacketPeer.STATE_CONNECTED:
			half_gone += 1
		else:
			server.hello.rpc()
	_ok(half_gone == 0, "the refused peer never sits in the list half gone (%d frames)" % half_gone)
	_ok(Array(server.multiplayer.get_peers()) == [stays], "only the other client is left")
	_ok(server.left == [id], "the server handles the leave once (%s)" % [server.left])
	_ok(_rooms[1].left == [id], "the other client hears it too (%s)" % [_rooms[1].left])
	_ok(_rooms[2].left.has(1), "the refused client is told (%s)" % [_rooms[2].left])
	for room in _rooms:
		room.multiplayer.multiplayer_peer.close()
	print("REFUSED PEER CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	finish()
