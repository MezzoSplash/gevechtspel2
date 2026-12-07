extends Node
## #482: the join screen explains the action, not the query. One line, no UDP-poort-android.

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

	menu.set_mp_tab(1) # Join
	await get_tree().process_frame
	await get_tree().process_frame
	var hint := menu.get_node("Center/Mp/Hint") as Label
	var ip := menu.get_node("Center/Mp/JoinRow/IpEdit") as LineEdit

	_ok(hint.text == "Click a server, then Connect.", "the hint is one short line (%s)" % hint.text)
	_ok(not hint.text.to_lower().contains("udp") and not hint.text.contains("+ 1")
		and not hint.text.to_lower().contains("double-click"),
		"and it explains the action, not the query")
	_ok(ip.placeholder_text == "Address", "the address field placeholder is Address (%s)" % ip.placeholder_text)

	menu.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("JOIN HINT CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)