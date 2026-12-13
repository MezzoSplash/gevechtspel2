extends Node
## #425, client half of tools/net_master.sh: the game with --master-server pointing at a local master.
## Opens Join and checks that the online list brought the announced server in as a row, that its own
## info query answered (Online · players · map), and that the --private server is not there.

var fails := 0


func _arg(key: String) -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return int(a.substr(key.length() + 1))
	return 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	var address := "127.0.0.1:%d" % _arg("port")
	var hidden := "127.0.0.1:%d" % _arg("private")
	_ok(Game.master.address.begins_with("127.0.0.1:"), "--master-server points the game at the local master (%s)" % Game.master.address)
	menu.set_mp_tab(1) # Join: refreshes the list and asks the master
	var status: Label = null
	for i in 100:
		await get_tree().create_timer(0.1).timeout
		if menu._server_rows.has(address):
			status = menu._server_rows[address].status
			if status.text.contains("Online"):
				break
	_ok(status != null, "the announced server has a row in the server list")
	_ok(status != null and status.text.contains("Online") and status.text.contains("Quay"), "its row shows its own status: %s" % (status.text if status else "-"))
	_ok(not menu._server_rows.has(hidden), "the --private server is not on the list")
	var note := menu._server_box.get_node("OnlineNote") as Label
	_ok(note.visible and note.text == "Servers online: 1", "the list says how many servers are online: %s" % note.text)
	print("NET MASTER CLIENT: %s" % ("OK" if fails == 0 else "FAIL"))
	get_tree().quit(0 if fails == 0 else 1)
