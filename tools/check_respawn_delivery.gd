extends Node
## Een respawn die aankomt vóórdat de pawn bestaat, mag niet verloren gaan (#141). Dat was de idle-bug:
## de server had de pawn al verplaatst, de client kreeg de respawn te vroeg, gooide hem weg en bleef op
## de oude spawn staan — 65 m van de servercopy, en de eerstvolgende claim werd een "correctie".
##   godot --headless --path . res://tools/check_respawn_delivery.tscn   → "RESPAWN DELIVERY CHECK OK"

var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	var host := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(host)
	await get_tree().create_timer(0.5).timeout

	# Twenty match (re)starts in a row: the server moves the pawn, and the client gets the transform
	# applied even when the RPC lands before the pawn exists.
	var worst := 0.0
	for i in 20:
		var peer := 900 + i
		var xf := Transform3D(Basis(), Vector3(30.0 + i, 1.0, -50.0 + i))
		Game.broadcast_respawn(peer, xf) # no pawn for this peer yet: must be kept, not dropped
		var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
		p.peer_id = peer
		p.position = Vector3(36.5, 4.0, 6.0) # where the client used to stand
		add_child(p)
		Game.take_pending_respawn(peer, p)
		worst = maxf(worst, p.position.distance_to(xf.origin))
		p.queue_free()
	_ok(worst < 1.0, "the client ends on the server's copy after 20 (re)starts (worst %.2f m)" % worst)

	# And the reverse order still works: pawn first, respawn second.
	var p2 := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p2.peer_id = 77
	p2.position = Vector3.ZERO
	add_child(p2)
	var xf2 := Transform3D(Basis(), Vector3(-20.0, 0.0, 12.0))
	Game.broadcast_respawn(77, xf2)
	_ok(p2.position.distance_to(xf2.origin) < 1.0, "a respawn for an existing pawn is applied at once")

	# The idle check: a pawn that stands still and keeps claiming never moves on the server's side.
	var before := p2.position
	for _i in 60:
		p2._accept_claim(before)
	_ok(p2.position.distance_to(before) < 0.001, "60 idle claims do not move the server's copy at all")

	print("RESPAWN DELIVERY CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)
