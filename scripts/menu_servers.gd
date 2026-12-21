class_name MenuServers
extends RefCounted
## #317: the Multiplayer screen of the menu — the Host/Join tabs, the official server, the saved and
## LAN server list with its status lines, direct connect with the recent servers and save-to-list.
## Split out of `scripts/menu.gd` as a pure move: the state (`_mp_tab`, the boxes, the rows) stays on
## the menu, the bodies are the old MainMenu methods with the menu passed in, and `menu.gd` keeps every
## name another script or a check calls as a thin wrapper.
##
## Join tab, top to bottom: OFFICIAL SERVER (the built-in Game.DEFAULT_FAVORITES, pinned), SERVER LIST
## (your saved servers, LAN finds and #425 the servers on the master's online list), DIRECT CONNECT
## (address, recent, save). Host tab: Host game, with #425 "List online" to appear on that list.

const SECTION_COLOR := Color(1.0, 0.84, 0.42)
const STATUS_DIM := Color(0.72, 0.76, 0.82)
const STATUS_OK := Color(0.55, 0.85, 0.55)
const STATUS_WARN := Color(0.95, 0.7, 0.3)
const STATUS_BAD := Color(0.85, 0.4, 0.35)
const MP_HINTS := ["Host a game here; others join with your address.", "Join the official server, pick one from the list, or type an address."]

## #425: online rows the list shows at most, and a counter so a late master reply for an older
## refresh does not add rows to a newer one.
const ONLINE_MAX := 30
var menu: MainMenu
var _online_gen := 0


func _init(m: MainMenu) -> void:
	menu = m


## "Recent servers" dropdown under the join row; picking one fills IP and port.
func build_recent_servers() -> void:
	menu._recent_pick = OptionButton.new()
	menu._recent_pick.name = "RecentServers"
	menu._recent_pick.custom_minimum_size = Vector2(0, 32)
	menu._recent_pick.item_selected.connect(menu._on_recent_picked)
	var row: Node = menu.get_node("Center/Mp/JoinRow")
	row.get_parent().add_child(menu._recent_pick)
	row.get_parent().move_child(menu._recent_pick, row.get_index() + 1)
	refresh_recent_servers()


func refresh_recent_servers() -> void:
	if not menu._recent_pick:
		return
	menu._recent_pick.clear()
	menu._recent_pick.add_item("Recent servers")
	for e in Game.recent_servers:
		menu._recent_pick.add_item(e)
	menu._recent_pick.select(0)
	menu._recent_pick.visible = Game.recent_servers.size() > 0 and menu._mp_tab == 1


func on_recent_picked(idx: int) -> void:
	if idx <= 0:
		return
	var e := menu._recent_pick.get_item_text(idx)
	var cut := e.rfind(":")
	if cut > 0:
		menu.set_host_ip(e.substr(0, cut))
		menu.set_host_port(int(e.substr(cut + 1)))
		Game.set_last_server(e)
	menu._recent_pick.select(0)


## Small gold caption that opens a section of the Join tab.
static func section_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", SECTION_COLOR)
	return l


## Builds the Host/Join tabs and the three Join sections around the scene's JoinRow.
func build_mp_tabs() -> void:
	var mp: VBoxContainer = menu.get_node("Center/Mp")
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for i in 2:
		var b := Button.new()
		b.text = "Join game" if i == 1 else "Host game"
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(0, 36)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: menu.set_mp_tab(i))
		tabs.add_child(b)
		menu._tab_buttons.append(b)
	mp.add_child(tabs)
	mp.move_child(tabs, menu.get_node("Center/Mp/NameRow").get_index() + 1)
	var host_button := menu.get_node("Center/Mp/HostButton") as Button
	menu._host_nodes.append(host_button)
	host_button.text = "Host game on this PC"
	var listed := CheckBox.new()
	listed.name = "ListOnline"
	listed.text = "List online"
	listed.tooltip_text = "Show this game in everyone's server list. Players see your public IP address."
	listed.button_pressed = Game.host_public
	listed.toggled.connect(func(on: bool) -> void:
		Game.host_public = on
		Game.save_settings()
	)
	mp.add_child(listed)
	mp.move_child(listed, host_button.get_index())
	menu._host_nodes.append(listed)
	var join_row: Node = menu.get_node("Center/Mp/JoinRow")
	join_row.add_child(watch_button(""))
	# 1) Official server, pinned on top.
	menu._fixed_box = VBoxContainer.new()
	menu._fixed_box.name = "FixedServer"
	menu._fixed_box.add_theme_constant_override("separation", 6)
	menu._fixed_box.add_child(section_label("OFFICIAL SERVER"))
	var fixed_rows := VBoxContainer.new()
	fixed_rows.name = "Rows"
	fixed_rows.add_theme_constant_override("separation", 6)
	menu._fixed_box.add_child(fixed_rows)
	mp.add_child(menu._fixed_box)
	mp.move_child(menu._fixed_box, join_row.get_index())
	# 2) Saved servers and LAN finds.
	menu._server_box = VBoxContainer.new()
	menu._server_box.name = "ServerList"
	menu._server_box.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	head.add_child(section_label("SERVER LIST"))
	var refresh := Button.new()
	refresh.text = "Refresh"
	refresh.tooltip_text = "Ask every server for status, players and ping again"
	refresh.pressed.connect(menu.refresh_server_list)
	head.add_child(refresh)
	var lan := Button.new()
	lan.text = "Find LAN games"
	lan.pressed.connect(func() -> void: Game.server_query.scan_lan(menu.host_port()))
	head.add_child(lan)
	menu._server_box.add_child(head)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 6)
	menu._server_box.add_child(rows)
	var online := Label.new()
	online.name = "OnlineNote"
	online.theme_type_variation = &"HintLabel"
	menu._server_box.add_child(online)
	var empty := Label.new()
	empty.name = "Empty"
	empty.text = "No saved or LAN servers yet. Save one below."
	empty.theme_type_variation = &"HintLabel"
	menu._server_box.add_child(empty)
	mp.add_child(menu._server_box)
	mp.move_child(menu._server_box, join_row.get_index())
	# 3) Direct connect: the scene's JoinRow, then recent and save.
	var direct := section_label("DIRECT CONNECT")
	direct.name = "DirectTitle"
	mp.add_child(direct)
	mp.move_child(direct, join_row.get_index())
	var add := HBoxContainer.new()
	add.name = "SaveRow"
	add.add_theme_constant_override("separation", 8)
	menu._fav_name = LineEdit.new()
	menu._fav_name.placeholder_text = "Name to save this address"
	menu._fav_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.add_child(menu._fav_name)
	var save := Button.new()
	save.text = "Save to list"
	save.custom_minimum_size = Vector2(100, 0)
	save.pressed.connect(func() -> void:
		if Game.add_favorite(menu._fav_name.text, "%s:%d" % [menu.host_ip(), menu.host_port()]):
			menu._fav_name.text = ""
			menu.refresh_server_list()
	)
	add.add_child(save)
	mp.add_child(add)
	var after: Node = menu._recent_pick if menu._recent_pick else join_row
	mp.move_child(add, after.get_index() + 1)
	var hint := menu.get_node("Center/Mp/Hint") as Label
	for n in [menu._fixed_box, menu._server_box, direct, join_row, menu._recent_pick, add, hint]:
		if n:
			menu._join_nodes.append(n)
	Game.server_query.server_info.connect(menu._on_server_info)
	menu.ip_edit.text_changed.connect(func(_t: String) -> void: remember_typed())
	menu.port_edit.text_changed.connect(func(_t: String) -> void: remember_typed())
	# #482: the UDP port + 1 sentence explained the query to whoever builds it. A player picks a
	# server and presses Connect; the query itself is unchanged.
	hint.text = "Click a server, then Connect."
	prefill_last_server()
	menu.set_mp_tab(menu._mp_tab)


func set_mp_tab(i: int) -> void:
	menu._mp_tab = clampi(i, 0, 1)
	var st := menu.get_node_or_null("Center/Mp/Status") as Label
	if st and (st.text in MP_HINTS):
		st.text = MP_HINTS[menu._mp_tab]
	for n in menu._host_nodes:
		(n as CanvasItem).visible = menu._mp_tab == 0
	for n in menu._join_nodes:
		(n as CanvasItem).visible = menu._mp_tab == 1
	# The host nodes are all shown on tab 0; the mode still decides which match rows belong there.
	if menu._mp_tab == 0:
		menu._refresh_bot_rows(menu.selected_mode())
		menu._refresh_limit_labels(menu.selected_mode())
	if menu._recent_pick and menu._mp_tab == 1:
		menu._recent_pick.visible = Game.recent_servers.size() > 0
	if menu._tab_buttons.size() == 2:
		menu._tab_buttons[menu._mp_tab].button_pressed = true
	if menu._mp_tab == 1:
		menu.refresh_server_list()


## Last server picked or joined; else the first saved one.
func prefill_last_server() -> void:
	var key := Game.last_server
	if key.is_empty() and not Game.recent_servers.is_empty():
		key = Game.recent_servers[0]
	if key.is_empty() and not Game.favorite_servers.is_empty():
		key = Game.favorite_servers[0].get_slice("|", 1)
	fill_address(key)


func fill_address(key: String) -> void:
	var cut := key.rfind(":")
	if cut <= 0:
		return
	menu.set_host_ip(key.substr(0, cut))
	menu.set_host_port(int(key.substr(cut + 1)))


## Typing an address counts as picking it, saved after a short pause (not per key).
func remember_typed() -> void:
	menu._typed_save_t += 1
	var mine: int = menu._typed_save_t
	menu.get_tree().create_timer(1.0, true).timeout.connect(func() -> void:
		if mine == menu._typed_save_t:
			Game.set_last_server("%s:%d" % [menu.host_ip(), menu.host_port()])
	)


## True for the built-in server(s) from Game.DEFAULT_FAVORITES (shown under OFFICIAL SERVER).
static func is_fixed_server(address: String) -> bool:
	for e in Game.DEFAULT_FAVORITES:
		if str(e).get_slice("|", 1) == address:
			return true
	return false


## Rebuilds both lists from Game.favorite_servers and asks every server (and the LAN) for status.
func refresh_server_list() -> void:
	if menu._server_box == null:
		return
	var rows := menu._server_box.get_node("Rows")
	var fixed_rows := menu._fixed_box.get_node("Rows")
	for box in [rows, fixed_rows]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	menu._server_rows.clear()
	menu._server_builds.clear()
	for e in Game.favorite_servers:
		var label := e.get_slice("|", 0) if e.contains("|") else ""
		var address := e.get_slice("|", 1) if e.contains("|") else e
		var fixed := is_fixed_server(address)
		add_server_row(fixed_rows if fixed else rows, label, address, true, fixed)
		Game.server_query.query(address)
	menu._fixed_box.visible = menu._mp_tab == 1 and fixed_rows.get_child_count() > 0
	update_list_empty()
	Game.server_query.scan_lan(Game.DEFAULT_PORT)
	ask_online()


## #425: the master's list. Each server on it gets a row and its own info query, like a saved one.
func ask_online() -> void:
	var note := menu._server_box.get_node("OnlineNote") as Label
	if Game.master == null or Game.master.address == "":
		note.visible = false
		return
	_online_gen += 1
	var gen := _online_gen
	note.visible = true
	note.text = "Online list: asking…"
	var note_id := note.get_instance_id() # #554: no captured node, the menu may be gone by the reply
	Game.master.request({"op": "list"}, func(reply: Dictionary) -> void:
		var n := instance_from_id(note_id) as Label
		if gen == _online_gen and n != null:
			on_online_list(reply, n)
	)


func on_online_list(reply: Dictionary, note: Label) -> void:
	if not bool(reply.get("ok", false)) or typeof(reply.get("servers")) != TYPE_ARRAY:
		note.text = "Online list unreachable."
		return
	var rows := menu._server_box.get_node("Rows")
	var shown := 0
	for raw in reply.servers:
		if shown >= ONLINE_MAX or typeof(raw) != TYPE_DICTIONARY:
			continue
		var address := str((raw as Dictionary).get("a", ""))
		if MasterLink.split_address(address).is_empty() or menu._server_rows.has(address):
			continue
		add_server_row(rows, MasterLink.clean_label((raw as Dictionary).get("n", "Server")), address, false, false, true)
		Game.server_query.query(address)
		shown += 1
	note.text = Language.t("Servers online: %d") % (reply.servers as Array).size()
	update_list_empty()


func update_list_empty() -> void:
	if menu._server_box:
		menu._server_box.get_node("Empty").visible = menu._server_box.get_node("Rows").get_child_count() == 0


## #431: Kijken = verbinden zonder te spelen. Met een adres vult hij dat eerst in (de officiële kaart).
func watch_button(address: String) -> Button:
	var b := Button.new()
	b.name = "WatchButton"
	b.text = "Watch"
	b.tooltip_text = "Join without playing: follow the players or fly around freely"
	b.custom_minimum_size = Vector2(72, 0)
	b.pressed.connect(func() -> void:
		if address != "":
			fill_address(address)
			Game.set_last_server(address)
		menu.spectate_pressed.emit()
	)
	return b


## One server: its name (click fills in, double-click joins), "address · status" under it, and on the
## right Join (official) or remove/save (×/+).
func add_server_row(rows: Node, label: String, address: String, saved: bool, fixed := false, online := false) -> void:
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 2)
	var item: Control = inner
	if fixed: # a framed card, so the official server stands out from the list
		item = PanelContainer.new()
		item.add_child(inner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	inner.add_child(row)
	var pick := Button.new()
	pick.text = label if label != "" else address
	pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.clip_text = true
	pick.tooltip_text = Language.t("%s\nClick to fill in, double-click to join") % address
	pick.pressed.connect(func() -> void:
		fill_address(address)
		Game.set_last_server(address)
	)
	pick.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.double_click:
			fill_address(address)
			menu.connect_pressed.emit()
	)
	row.add_child(pick)
	var act := Button.new()
	if fixed:
		act.text = "Join"
		act.tooltip_text = Language.t("Connect to %s") % address
		act.custom_minimum_size = Vector2(72, 0)
		act.pressed.connect(func() -> void:
			fill_address(address)
			Game.set_last_server(address)
			menu.connect_pressed.emit()
		)
		row.add_child(watch_button(address))
	else:
		act.text = "×" if saved else "+"
		act.tooltip_text = "Remove from list" if saved else "Save to list"
		act.custom_minimum_size = Vector2(32, 0)
		act.pressed.connect(func() -> void:
			if saved:
				Game.remove_favorite(address)
			else:
				Game.add_favorite(label if online else "LAN", address)
			menu.refresh_server_list()
		)
	row.add_child(act)
	var status := Label.new()
	status.text = Language.t("%s · Checking…") % address
	status.add_theme_font_size_override("font_size", 13)
	status.add_theme_color_override("font_color", STATUS_DIM)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	inner.add_child(status)
	rows.add_child(item)
	menu._server_rows[address] = {"status": status}
	if saved or online:
		# No answer in 2 s: offline (or the query port is blocked).
		menu.get_tree().create_timer(2.0, true).timeout.connect(func() -> void:
			if is_instance_valid(status) and status.text.ends_with(Language.t("Checking…")):
				status.text = Language.t("%s · Offline, no reply") % address
				status.add_theme_color_override("font_color", STATUS_BAD)
		)


func on_server_info(address: String, info: Dictionary, ping_ms: int, lan: bool) -> void:
	if menu._server_box == null:
		return
	if not menu._server_rows.has(address):
		if not lan:
			return
		add_server_row(menu._server_box.get_node("Rows"), "LAN", address, false)
		update_list_empty()
	var status: Label = menu._server_rows[address].status
	if not is_instance_valid(status):
		return
	var same := str(info.get("v", "")) == Game.NET_VERSION
	var build := str(info.get("build", ""))
	menu._server_builds[address] = build
	status.text = Language.t("%s · Online · %d/%d players · %s %s · %d ms") % [address,
		int(info.get("players", 0)), int(info.get("max", 10)),
		str(info.get("map", "?")), str(info.get("mode", "")), ping_ms
	]
	if build != "":
		status.text = "%s · build %s" % [status.text, build]
	if not same:
		status.text = "%s · %s" % [status.text, VersionNotice.row_text(Game.NET_VERSION, str(info.get("v", "?")), build)]
	status.tooltip_text = Language.t("%d bots") % int(info.get("bots", 0))
	status.add_theme_color_override("font_color", STATUS_OK if same else STATUS_WARN)
