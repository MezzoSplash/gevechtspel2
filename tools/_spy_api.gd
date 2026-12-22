extends MultiplayerAPIExtension
## Sits in front of the real SceneMultiplayer and writes down every RPC the game sends, so a headless check
## can see what the clients would hear without a second process. Everything still goes through `base`.
##   var spy = load("res://tools/_spy_api.gd").new(); spy.install(get_tree())

var base: MultiplayerAPI
var sent: Array = [] # [method: StringName, args: Array], oldest first


func install(tree: SceneTree) -> void:
	base = tree.get_multiplayer()
	tree.set_multiplayer(self)


func uninstall(tree: SceneTree) -> void:
	tree.set_multiplayer(base)


## The last call of `method` whose first argument is `first`, or [].
func last(method: StringName, first: Variant) -> Array:
	for i in range(sent.size() - 1, -1, -1):
		if sent[i][0] == method and sent[i][1][0] == first:
			return sent[i][1]
	return []


func _rpc(peer: int, object: Object, method: StringName, args: Array) -> Error:
	sent.append([method, args])
	if peer > 1 and not base.get_peers().has(peer):
		return OK # meant for a client the check does not have
	return base.rpc(peer, object, method, args)


func _poll() -> Error:
	return base.poll()


func _object_configuration_add(object: Object, config: Variant) -> Error:
	return base.object_configuration_add(object, config)


func _object_configuration_remove(object: Object, config: Variant) -> Error:
	return base.object_configuration_remove(object, config)


func _set_multiplayer_peer(p: MultiplayerPeer) -> void:
	base.multiplayer_peer = p


func _get_multiplayer_peer() -> MultiplayerPeer:
	return base.multiplayer_peer


func _get_unique_id() -> int:
	return base.get_unique_id()


func _get_remote_sender_id() -> int:
	return base.get_remote_sender_id()


func _get_peer_ids() -> PackedInt32Array:
	return base.get_peers()
