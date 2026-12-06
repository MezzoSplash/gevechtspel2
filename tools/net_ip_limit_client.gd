extends Node
## #457 stap 2, netwerkhelft: één client tegen de dedicated server uit tools/net_ip_limit.sh (poort
## 7799, GSP_IP_LIMIT_TEST_PUBLIC=1). Draait mee in een lus: de eerste keer moet de speler binnenkomen,
## boven NetGuard.MAX_ATTEMPTS pogingen binnen een minuut moet de server hem weigeren.
## Exitcode: 0 = binnen (pawn gekregen), 3 = geweigerd door de server, 2 = time-out.
## De bash-half controleert daarnaast server.log (join, leave, reject).
## Heet bewust geen `check_*`: run_checks.sh pakt elke `check_*.gd`/`check_*.tscn` en deze heeft zijn
## eigen server nodig, net als de andere net_*-checks.
##   tools/net_ip_limit.sh

const PORT := 7799



## #141: the shell script picks a free port for this run (`-- port=NNNN`), so two net checks can run at
## the same time without ever meeting on one port.
func _port(default_port: int) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("port="):
			return int(a.substr(5))
	return default_port

func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var state := {"refused": false} # een lambda vangt een bool op waarde; een Dictionary is gedeeld
	multiplayer.server_disconnected.connect(func() -> void: state.refused = true)
	var menu = main.get_node("CanvasLayer/Menu")
	menu.set_host_ip("127.0.0.1")
	menu.set_host_port(_port(PORT))
	menu.connect_pressed.emit()
	var me: Player = null
	for i in 60: # 6 s: de weigering valt 0,15 s na de handshake, een gewone join duurt korter
		await get_tree().create_timer(0.1).timeout
		me = Game.player_for_peer(multiplayer.get_unique_id())
		if me != null or state.refused:
			break
	if me != null:
		print("IP LIMIT NET CLIENT: joined")
		# GSP_IP_LIMIT_HOLD (s): hoe lang de client blijft zitten. De netcheck zet dit om de
		# gelijktijdige limiet te kunnen raken; standaard gaat hij zo snel weg.
		var hold := OS.get_environment("GSP_IP_LIMIT_HOLD")
		var secs := 0.4 if not hold.is_valid_float() else maxf(float(hold), 0.4)
		await get_tree().create_timer(secs).timeout
		if multiplayer.multiplayer_peer != null:
			multiplayer.multiplayer_peer.close() # de leave die de server moet loggen
		get_tree().quit(0)
		return
	print("IP LIMIT NET CLIENT: %s" % ("refused" if state.refused else "timeout"))
	get_tree().quit(3 if state.refused else 2)
