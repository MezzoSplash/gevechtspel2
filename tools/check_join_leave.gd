extends "res://tools/_check_base.gd"
## #575: joining and leaving on the real main scene, with clients that need no network (_fake_peer.gd).
## 1. A player who is gone again before the 0.2 s spawn beat leaves no pawn behind.
## 2. Leaving the lobby frees the place of that address; four at the same time is still the limit.
## 3. Who comes back to the lobby gets the same name, not "Gianni (2)".
## 4. A refused connection is not announced as "left"; a real player still is.

const ADDRESS := "82.1.2.3"

var _m: Node
var _peer: MultiplayerPeerExtension
var _left: Array[String] = []


func _ready() -> void:
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(_m)
	await get_tree().create_timer(1.0).timeout
	Game.presence.connect(func(n: String, joined: bool, _team: int) -> void:
		if not joined:
			_left.append(n))
	_m._reset_match_state()
	_m._menu_match = false
	(multiplayer as SceneMultiplayer).auth_callback = Callable() # the version handshake is not under test
	_peer = (load("res://tools/_fake_peer.gd") as GDScript).new() as MultiplayerPeerExtension
	multiplayer.multiplayer_peer = _peer
	Game.is_offline = false
	await _match()
	_lobby()
	_host_stops()
	print("JOIN LEAVE CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	finish()


func _match() -> void:
	_peer.join(101)
	await get_tree().create_timer(0.7).timeout
	_ok(Game.player_for_peer(101) != null, "a player who stays gets a pawn")
	_peer.leave(101)
	await get_tree().create_timer(0.1).timeout
	_ok(Game.player_for_peer(101) == null, "that pawn goes when the player leaves")
	_ok(_left.size() == 1, "and everyone reads that the player left (%s)" % [_left])
	_left.clear()

	_peer.join(102)
	await get_tree().create_timer(0.05).timeout
	_peer.leave(102)
	await get_tree().create_timer(1.5).timeout
	_ok(Game.player_for_peer(102) == null, "gone again within 0.2 s: no pawn stays behind")
	_ok(not Game.scores.has(102), "and no row on the scoreboard")
	_left.clear()

	var spec := Spectator.of(_m)
	spec.slots = 0
	spec.wants[103] = true # a spectator for whom there is no seat: refused
	_peer.join(103)
	await get_tree().create_timer(0.4).timeout
	_ok(not multiplayer.get_peers().has(103), "a refused connection is closed")
	_ok(_left.is_empty(), "and nobody reads that it left (%s)" % [_left])


## A connection has no address here, so the public one is written down the way on_peer_connected does it.
func _join_from(id: int) -> void:
	_peer.join(id)
	NetGuard.note_leave(id, _m._live_per_ip, _m._ip_of_peer)
	NetGuard.note_join(id, ADDRESS, _m._live_per_ip, _m._ip_of_peer)


func _refused() -> bool:
	return NetGuard.reason_to_refuse(ADDRESS, _m._live_per_ip, {}, {}, 1.0) != ""


## What submit_display_name does for a client in the lobby; the sender id only exists inside an RPC.
func _name_in_lobby(id: int, n: String) -> String:
	var got := Game.unique_name(id, n)
	Game.pending_names[id] = got
	Game.pending_teams[id] = 1
	Game.set_lobby_member(id, got, 1)
	return got


func _lobby() -> void:
	Game.in_lobby = true
	for i in 4:
		_join_from(200 + i)
		_peer.leave(200 + i)
	_ok(not _refused(), "after leaving the lobby four times the address is welcome (%s)" % [_m._live_per_ip])
	_ok(not _m._join_at.has(200) and not _m._addr_of_peer.has(200), "and nothing about that peer is kept")
	for i in 3:
		_join_from(210 + i)
	_ok(not _refused(), "three at once from one address: the fourth may come in")
	_join_from(213)
	_ok(_refused(), "four at once from one address: the fifth is refused")
	_peer.leave(210)
	_ok(not _refused(), "one of them leaves: there is room again")

	_peer.join(220)
	_ok(_name_in_lobby(220, "Gianni") == "Gianni", "first time in the lobby: Gianni")
	_ok(_name_in_lobby(211, "Gianni") == "Gianni (2)", "a second Gianni at the same time is still Gianni (2)")
	_peer.leave(211)
	_peer.leave(220)
	_peer.join(221)
	var again := _name_in_lobby(221, "Gianni")
	_ok(again == "Gianni", "left and back in the lobby: %s" % again)
	_ok(not Game.pending_teams.has(220), "the old team pick is forgotten")


## The host goes back to the menu with friends still connected, and hosts again.
func _host_stops() -> void:
	_m._reset_match_state()
	_ok(_m._live_per_ip.is_empty() and _m._ip_of_peer.is_empty(), "a new session starts with every place free (%s)" % [_m._live_per_ip])
