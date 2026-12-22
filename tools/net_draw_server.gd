extends Node
## #588, server half: a dedicated TDM server. Once a client plays, it lets four rounds run out of time with
## a fixed score and appends what its own round_ended said to $DRAW_VIEW. The client half (check_net_draw)
## must have heard the same. Started by tools/net_draw.sh; not a check on its own.
const ROUNDS := [[0, 0], [3, 3], [4, 3], [3, 4]]
const GAP := 1.0 # s, shorter than Game.ROUND_END_TIME, so the match itself does not move on in between

var _said: Array = []


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main) # RPC paths need /root/Main, like the real game
	Game.round_ended.connect(func(w: int, n: String, _s: Dictionary) -> void: _said.append([w, n]))
	while not _client_plays():
		await get_tree().create_timer(0.1).timeout
	await get_tree().create_timer(2.0).timeout # the join burst has landed
	for r in ROUNDS:
		Game.team_kills = (r as Array).duplicate()
		Game._round_active = true
		Game._round_timer = Game.round_time
		Game.update_round_timer(0.0)
		await get_tree().create_timer(GAP).timeout
	var f := FileAccess.open(OS.get_environment("DRAW_VIEW"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_said))
	f.close()


func _client_plays() -> bool:
	if multiplayer.multiplayer_peer == null or multiplayer.get_peers().is_empty() or not Game._round_active:
		return false
	return Game.player_for_peer(multiplayer.get_peers()[0]) != null
