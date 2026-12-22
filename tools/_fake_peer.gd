extends MultiplayerPeerExtension
## A server peer without a network, for the headless checks: `join(id)` and `leave(id)` make the real
## SceneMultiplayer admit and drop a client, so get_peers() and the peer signals behave as in a match.
## Whatever the server sends is thrown away.


func join(id: int) -> void:
	peer_connected.emit(id)


func leave(id: int) -> void:
	peer_disconnected.emit(id)


func _get_available_packet_count() -> int:
	return 0


func _get_max_packet_size() -> int:
	return 1 << 24


func _get_packet_script() -> PackedByteArray:
	return PackedByteArray()


func _put_packet_script(_buffer: PackedByteArray) -> Error:
	return OK


func _get_packet_channel() -> int:
	return 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return MultiplayerPeer.TRANSFER_MODE_RELIABLE


func _get_packet_peer() -> int:
	return 0


func _set_transfer_channel(_channel: int) -> void:
	pass


func _get_transfer_channel() -> int:
	return 0


func _set_transfer_mode(_mode: MultiplayerPeer.TransferMode) -> void:
	pass


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return MultiplayerPeer.TRANSFER_MODE_RELIABLE


func _set_target_peer(_id: int) -> void:
	pass


func _is_server() -> bool:
	return true


func _is_server_relay_supported() -> bool:
	return true


func _poll() -> void:
	pass


func _close() -> void:
	pass


func _disconnect_peer(id: int, _force: bool) -> void:
	leave.call_deferred(id)


func _get_unique_id() -> int:
	return 1


func _set_refuse_new_connections(_on: bool) -> void:
	pass


func _is_refusing_new_connections() -> bool:
	return false


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return MultiplayerPeer.CONNECTION_CONNECTED
