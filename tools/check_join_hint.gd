extends Node
## #482/#596: the Multiplayer screen shows no sentence that explains itself: the buttons say it. The
## status line is there only while a host or a join has something to report.

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _ready() -> void:
	await get_tree().process_frame
	var menu := (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(menu)
	await get_tree().create_timer(0.8).timeout
	menu.show_screen("mp")
	var status := menu.get_node("Center/Mp/Status") as Label
	var ip := menu.get_node("Center/Mp/JoinRow/IpEdit") as LineEdit
	for tab in 2: # Host, Join
		menu.set_mp_tab(tab)
		await get_tree().process_frame
		_ok(not status.visible, "tab %d: no status line without news" % tab)
	for l: Label in menu.get_node("Center/Mp").find_children("*", "Label", true, false):
		var t := l.text.to_lower()
		_ok(not t.contains("udp") and not t.contains("127.0.0.1") and not t.contains("double-click"),
			"no line explains the network (%s)" % l.name)
	menu.set_status("Could not connect to server")
	_ok(status.visible and status.text == "Could not connect to server", "a failed join is still told")
	menu.set_status("")
	_ok(not status.visible, "and the line goes away with it")
	_ok(ip.placeholder_text == "Address", "the address field placeholder is Address (%s)" % ip.placeholder_text)

	menu.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("JOIN HINT CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
