extends Node
## Menu state dump (#317). `check_menu_choices` proves the chips behave; a pure move of the match
## rows has to prove the menu ends up in exactly the same state, so this writes every value the
## match flow reads, for every map × mode, plus the row visibilities and the chip labels.
##   godot --headless --path . res://tools/check_menu_state.tscn -- out=/tmp/menu_state.csv
## Diff two checkouts with `tools/menu_state.sh <other-root>`: equal files mean nothing changed.

var out := "/tmp/menu_state.csv"
var rows: PackedStringArray = []
var fails := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	_dump.call_deferred()


func _dump() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().create_timer(1.0).timeout
	var menu = main.get_node("CanvasLayer/Menu")
	if menu == null:
		print("MENU STATE CHECK FAILED: no menu node")
		get_tree().quit(1)
		return
	menu.show_screen("solo")
	for i in 3:
		await get_tree().process_frame
	var saw_maps := 0
	for map_id in Maps.ORDER:
		for mode in range(Game.MODE_TDM, Game.MODE_LAST + 1):
			menu.set_match_choice(map_id, mode)
			for i in 3:
				await get_tree().process_frame
			rows.append(_line(str(map_id), mode, menu))
			saw_maps += 1
	# The pickers and their handlers: a total, one side, one spin box.
	var probes := [
		["bots_total_7", "total", 7],
		["bots_total_10", "total", 10],
		["ally_4", "ally", 4],
		["enemy_3", "enemy", 3],
		["kills_13", "kills", 13],
	]
	for p in probes:
		menu.set_match_choice(&"quay", Game.MODE_TDM)
		for i in 2:
			await get_tree().process_frame
		match p[1]:
			"total":
				menu.set_bots_total(p[2])
			"ally":
				menu._ally_boxes[0].value = p[2]
			"enemy":
				menu._enemy_boxes[0].value = p[2]
			"kills":
				menu._kill_boxes[0].value = p[2]
		for i in 3:
			await get_tree().process_frame
		rows.append(_line(p[0], Game.MODE_TDM, menu))
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_line("case,mode,sel_map,sel_mode,kills,time,bots,ally,enemy,skill,kills_suffix,kills_vis,time_vis,bots_vis,ally_vis,enemy_vis,team_vis,map_chip,mode_chip,ctf_off,defuse_off,blurb")
	for r in rows:
		f.store_line(r)
	f.close()
	if saw_maps < 30:
		fails += 1
	print("MENU STATE CHECK %s (%d cases) -> %s" % ["OK" if fails == 0 else "FAILED", rows.size(), out])
	get_tree().quit(0 if fails == 0 else 1)


func _line(case: String, mode: int, menu) -> String:
	var kills_row: Control = menu._kill_boxes[0].get_parent()
	var time_row: Control = menu._time_boxes[0].get_parent()
	var map_chip: ChoiceRow = menu._map_opts[0]
	var mode_chip: ChoiceRow = menu._mode_opts[0]
	var blurb: String = menu._map_blurbs[0].text.replace("\n", " | ")
	return "%s,%d,%s,%d,%d,%d,%d,%d,%d,%d,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%s" % [
		case, mode, str(menu.selected_map()), menu.selected_mode(),
		menu.selected_kills(), menu.selected_time_min(), menu.selected_bots(),
		menu.selected_bot_allies(), menu.selected_bot_enemies(), menu.selected_bot_difficulty(),
		menu._kill_boxes[0].suffix,
		int(kills_row.visible), int(time_row.visible),
		int(menu._bot_boxes[0].get_parent().visible),
		int(menu._ally_boxes[0].get_parent().visible),
		int(menu._enemy_boxes[0].get_parent().visible),
		int(menu.get_node("Center/Solo/TeamRow").visible),
		map_chip.selected, mode_chip.selected,
		int(mode_chip.is_item_disabled(Game.MODE_CTF)) if mode_chip.item_count > Game.MODE_CTF else -1,
		int(mode_chip.is_item_disabled(Game.MODE_DEFUSE)) if mode_chip.item_count > Game.MODE_DEFUSE else -1,
		blurb,
	]
