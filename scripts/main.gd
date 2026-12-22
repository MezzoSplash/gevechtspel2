extends Node3D
## Arena root: menu, match flow (warmup → play → final killcam → end → intermission), and pawn spawn.
## Server (or offline host) is the only one that creates players/bots.

# #317: het net-, spawn- en sessiedeel staan in MainNet, MainSpawn en MainSessions (scripts/main_*.gd).
# De staat hieronder blijft hier; die helpers krijgen `self` mee.

enum MatchState { WARMUP, FREEZE, PLAYING, ROUND_END, INTERMISSION, KILLCAM }

@onready var players_root: Node3D = $Players
@onready var spawner: MultiplayerSpawner = $MultiplayerSpawner
@onready var hud: Hud = $CanvasLayer/Hud
@onready var menu = $CanvasLayer/Menu
@onready var pause_ui = $CanvasLayer/Pause
@onready var world: Node3D = $World

var map_node: Node3D # the loaded map scene under World
var _loaded_map: StringName = &""
var _nav_baked_for: StringName = &""
var _recent_spawns: Array[Dictionary] = [] # FFA: {pos, t} handed out lately

var _leaving := false
var class_select: ClassSelect

var _spawn_i := [0, 0] # next spawn index per team
var _match_state := MatchState.WARMUP
var _state_timer := 0.0
var _bot_id_counter := -1 # bots use negative peer_ids: -1, -2, …
var _version_mismatch := "" # server's NET_VERSION when the auth step refused us
var _join_at := {}          # peer id -> unix time it connected, for the leave line in server.log
var _live_per_ip := {}      # publiek ip -> aantal verbonden peers (begrenzing per adres)
var _attempts := {}         # ip -> tijden van pogingen binnen _window_s
var _window_s := NetGuard.WINDOW_S # testhaak: alleen tools/net_ip_limit.sh zet dit ruimer (zie _ready)
var _blocks := {}           # ip -> unix-tijd tot wanneer het adres geweigerd is
var _ip_of_peer := {}       # peer id -> ip, alleen voor een geaccepteerde join (leave trekt hierop af)
var _addr_of_peer := {}     # peer id -> "ip:poort" van de join, voor de leave-regel
var _force_public_test := false # testhaak voor tools/net_ip_limit.sh; zie MainNet.limit_ip
var _killcam_sent := false
## True while the home menu is up: the offline match clock then runs a bot-only background match.
## It loops on its own (no final killcam) and every Play / Host / Join tears it down first.
var _menu_match := true
var trials: Node3D # #325: de lopende Trials-run, als die er is
var trials_hud: CanvasLayer
var _port_forward: PortForward # #425: open poorten zolang wij host zijn
var tutorial: Node3D # #429: de lopende tutorial, als die er is
var tutorial_hud: CanvasLayer
var clip_view := false # #427: a saved killcam clip plays (menu → Clips, or --play-clip)
var _quit_after_clip := false # --play-clip: close the game when the clip is over (the video export)


func _ready() -> void:
	DisplayServer.window_set_title("Gevechtspel")
	Game.spawn_picker = _pick_respawn
	Game.match_config_handler = _on_match_config
	add_child(CareerTracker.new()) # #428: telt eigen kills, style en uitdagingen mee (lokaal)
	add_child(PadInput.new()) # #430: welk apparaat het laatst werd gebruikt, en de sprint-latch van L3
	var args := _parse_args()
	if MasterServer.maybe_run(self, args):
		return # #425: dit proces is de master server, geen spel
	Game.master.configure(args)
	_try_renderer_relaunch(args)
	# Menu backdrop: the map you played last (or the one the server CLI asks for).
	Game.map_id = args.map if args.map != &"" else Game.last_map
	Game.mode = int(args.mode) if int(args.mode) >= 0 else Game.last_mode
	if int(args.kills) < 0 and int(args.mode) >= 0 and bool(args.server):
		args.kills = Game.default_kills_for(int(args.mode)) # --mode style-tdm alone gets 3000, not a saved kill limit
	if int(args.kills) >= 0:
		Game.last_kills = clampi(int(args.kills), Game.KILLS_MIN, Game.KILLS_MAX)
	if int(args.time_min) >= 0:
		Game.last_time_min = clampi(int(args.time_min), Game.TIME_MIN_MINUTES, Game.TIME_MAX_MINUTES)
	if int(args.style) >= 0:
		# --style 25000 is the total for the round: back to a per-minute rate (25 000 / 10 min / 100 = 25)
		var rate := roundi(float(args.style) / float(Game.STYLE_UNIT * Game.last_time_min))
		Game.last_kills = clampi(rate, Game.KILLS_MIN, Game.KILLS_MAX)
	if int(args.bots) >= 0:
		Game.last_bots = clampi(int(args.bots), 0, Game.BOT_COUNT_MAX)
	if int(args.get("bots_allies", -1)) >= 0:
		Game.last_bot_allies = clampi(int(args.bots_allies), 0, Game.BOT_COUNT_MAX)
	if int(args.get("bots_enemies", -1)) >= 0:
		Game.last_bot_enemies = clampi(int(args.bots_enemies), 0, Game.BOT_COUNT_MAX)
	Game.kill_limit = Game.last_kills
	Game.round_time = float(Game.last_time_min * 60)
	Game.bot_count = Game.last_bots
	if int(args.bot_difficulty) >= 0:
		Game.last_bot_difficulty = int(args.bot_difficulty)
	Game.bot_difficulty = Game.last_bot_difficulty
	# Test only (#384): a dedicated server can hand every human the LOS charge at spawn, so a
	# two-process check can exercise the chain without grinding seven kills first.
	Game.test_los = bool(args.get("test_los", false))
	Game.test_overdrive = bool(args.get("test_overdrive", false))
	# Testhaak voor tools/net_ip_limit.sh: loopback telt dan als publiek adres (zie MainNet.limit_ip).
	# Een omgevingsvariabele, geen launch-flag: hij hoort nooit in een gewone serverstart te staan.
	_force_public_test = OS.get_environment("GSP_IP_LIMIT_TEST_PUBLIC") == "1"
	# Testhaak 2: op een drukke machine starten veertien testprocessen niet binnen 60 s. Alleen het
	# netwerkscript zet dit venster ruimer; een echte server laat het op WINDOW_S. NetGuard.window_from
	# klemt het op WINDOW_S, dus een kleiner getal versoepelt de limiet nooit.
	_window_s = NetGuard.window_from(OS.get_environment("GSP_IP_LIMIT_TEST_WINDOW"))
	print("bots: %d, difficulty %s" % [Game.bot_count, Game.BOT_DIFFICULTY_IDS[Game.bot_difficulty]])
	_load_map(Game.map_id, false)
	if has_node("MenuCamera"):
		$MenuCamera.current = true
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	spawner.spawn_path = NodePath("../Players")
	spawner.spawn_function = _spawn_player_node
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_setup_version_auth()
	Game.local_player_ready.connect(_on_local_player_ready)
	Game.round_ended.connect(_on_round_ended)
	Game.match_starting.connect(_on_match_starting)
	Game.lobby_changed.connect(_on_lobby_changed)
	menu.play_local_pressed.connect(_play_locally)
	menu.host_pressed.connect(_host_game)
	menu.connect_pressed.connect(_connect_to_server)
	menu.match_choice_changed.connect(_on_menu_match_choice)
	if menu.has_signal("trials_pressed"):
		menu.trials_pressed.connect(_play_trials)
	if menu.has_signal("daily_pressed"):
		menu.daily_pressed.connect(_play_daily)
	if menu.has_signal("style_pressed"):
		menu.style_pressed.connect(_play_style)
	if menu.has_signal("tutorial_pressed"):
		menu.tutorial_pressed.connect(_play_tutorial)
	if menu.has_signal("clip_play_pressed"):
		menu.clip_play_pressed.connect(_play_clip)
	Game.killcam.clip_done.connect(_on_clip_done)
	if menu.has_signal("start_match_pressed"):
		menu.start_match_pressed.connect(_start_match_from_lobby)
	if menu.has_signal("lobby_team_picked"):
		menu.lobby_team_picked.connect(_lobby_pick_team)
	if menu.has_signal("lobby_leave_pressed"):
		menu.lobby_leave_pressed.connect(_leave_to_menu)
	if pause_ui:
		pause_ui.resume_pressed.connect(_resume_game)
		pause_ui.leave_pressed.connect(_leave_to_menu)
		pause_ui.change_class_pressed.connect(_open_change_class)
	class_select = ClassSelect.new()
	class_select.name = "ClassSelect"
	$CanvasLayer.add_child(class_select)
	class_select.picked.connect(_on_class_picked)
	class_select.back_pressed.connect(_open_pause)
	Game.loadouts.loadout_applied.connect(_on_loadout_applied)
	# --name overrides this launch only. Game.set_player_name would write settings.cfg.
	if args.get("name", "") != "":
		Game.player_name = Game.clean_name(str(args["name"]))
		menu.set_player_name(Game.player_name)
	if args.has("tutorial") and int(args.get("tutorial", -1)) >= 0:
		# #429: --tutorial start meteen in de movement-tutorial.
		_play_tutorial()
		return
	if str(args.get("play_clip", "")) != "":
		# #427: --play-clip FILE speelt een bewaarde clip en sluit dan af (ook als het niet lukt).
		_quit_after_clip = true
		if not MainSessions.start_clip_view(self, str(args.play_clip)):
			push_error("Clip kan niet worden afgespeeld: %s" % str(args.play_clip))
			get_tree().quit.call_deferred(1)
		return
	if args.get("style_trial", false):
		# #325: --style-trial start meteen de style-trial (op --map, anders Townhouses).
		_play_style(args.map)
		return
	if int(args.get("trials", -1)) >= 0:
		# #325: --trials [line] start meteen in Trials; handig voor de check en een snelle blik.
		_play_trials(int(args["trials"]), args.map)
		return
	if args.get("server", false):
		_start_server(int(args.get("port", Game.DEFAULT_PORT)), true, Game.map_id, Game.mode)
		return
	if str(args.get("connect", "")) != "":
		menu.set_host_ip(str(args["connect"]))
		menu.set_host_port(int(args.get("port", Game.DEFAULT_PORT)))
		_connect_to_server()
		return
	menu.visible = true


## Graphics > Renderer: Godot can only choose its renderer at startup, so a preference that is not
## "Auto" relaunches this process once with --rendering-method (and a marker so it cannot loop).
func _try_renderer_relaunch(args: Dictionary) -> void:
	var headless := Game.display_headless()
	var editor := OS.has_feature("editor")
	if not Game.should_relaunch(Game.renderer_choice, OS.get_cmdline_user_args(), bool(args.get("server", false)), headless, editor, RenderingServer.get_current_rendering_method()):
		return
	var method: String = Game.RENDERER_IDS[Game.renderer_choice]
	if Game.relaunch_with_renderer(method):
		print("RENDERER: restarting with --rendering-method %s" % method)
		get_tree().quit()


func _setup_version_auth() -> void:
	MainNet.setup_version_auth(self)


func _on_peer_authenticating(id: int) -> void:
	MainNet.on_peer_authenticating(self, id)


func _on_auth_data(id: int, data: PackedByteArray) -> void:
	MainNet.on_auth_data(self, id, data)


func _on_peer_authentication_failed(id: int) -> void:
	MainNet.on_peer_authentication_failed(self, id)


func _show_version_dialog(server_v: String) -> void:
	MainNet.show_version_dialog(self, server_v)


func _drop_to_menu(status: String) -> void:
	_leave_to_menu()
	_set_status(status)


## Map scene under World. The old one goes at once (same node names, and no one may hit its
## colliders after this). Bots only run on the match authority, so only it bakes the navmesh.
func _load_map(id: StringName, bake: bool) -> void:
	if not Maps.has(id):
		id = Maps.DEFAULT
	if _loaded_map != id or map_node == null:
		if map_node:
			world.remove_child(map_node)
			map_node.free()
		var scene := load(str(Maps.info(id).scene)) as PackedScene
		map_node = scene.instantiate() as Node3D
		world.add_child(map_node)
		MapAmbience.attach(map_node, id) # #546: not on a dedicated server or headless
		Game.map_kill_y = float(map_node.get_meta(&"kill_y", Maps.kill_y(id)))
		if not Game.display_headless():
			Gfx.apply_global(Game.gfx_quality)
			Gfx.apply_map(map_node, Game.gfx_quality)
			Game.apply_shadows(map_node)
		_loaded_map = id
		_nav_baked_for = &""
		if Game.impacts:
			Game.impacts.clear()
		var cam: Array = Maps.info(id).menu_cam
		if has_node("MenuCamera"):
			$MenuCamera.global_position = cam[0]
			$MenuCamera.look_at(cam[1])
		print("MAP: loaded %s" % Maps.display_name(id))
	if bake and _nav_baked_for != id:
		_nav_baked_for = id
		_bake_nav.call_deferred() # CSG builds its collision deferred after entering the tree


## Menu backdrop follows the map picker (not while a session or lobby is open).
func _on_menu_match_choice(id: StringName, _mode: int) -> void:
	if Game.is_offline and not Game.in_lobby and not hud.visible:
		if id != _loaded_map:
			_reset_match_state() # background bots must not stand on (or fall out of) the old map
		_load_map(id, false)


## Server/offline picks map+mode; clients get here through Game.sync_match_config.
func _on_match_config(id: StringName, mode: int) -> void:
	_load_map(id, Game._is_match_authority())
	if menu and menu.has_method("set_lobby_match_info"):
		menu.set_lobby_match_info(id, mode)
	# Pickups belong to a match, not to the menu backdrop (#144). The authority builds the state, every
	# machine builds the visuals from the same map data.
	Pickups.setup(Game, map_node, id)
	print("MATCH: %s on %s" % [Game.mode_name(mode), Maps.display_name(id)])


## Runtime navmesh from arena collision: NavBaker (scripts/nav_baker.gd).
func _bake_nav() -> void:
	NavBaker.bake(map_node)


func _parse_args() -> Dictionary:
	return LaunchArgs.parse(OS.get_cmdline_user_args())


## Match clock. Clients do not tick this; they get time/scores over RPC.
func _process(delta: float) -> void:
	Game.menu_match = _menu_match
	if Game.in_lobby or clip_view:
		return
	if not multiplayer.is_server() and not Game.is_offline:
		return
	if Game.trials:
		# Trials heeft geen matchklok, geen scores en geen killcam: de run telt zijn eigen tijd.
		if trials_hud and trials_hud.has_method("refresh"):
			trials_hud.refresh(trials)
		return
	if _match_state == MatchState.WARMUP:
		_tick_warmup(delta)
	elif _match_state == MatchState.FREEZE:
		_tick_freeze(delta)
	elif _match_state == MatchState.PLAYING:
		_tick_playing(delta)
	elif _match_state == MatchState.KILLCAM:
		_tick_killcam(delta)
	elif _match_state == MatchState.ROUND_END:
		_tick_round_end(delta)
	elif _match_state == MatchState.INTERMISSION:
		_tick_intermission(delta)


func _tick_warmup(delta: float) -> void:
	_state_timer += delta
	if _state_timer >= Game.WARMUP_TIME:
		_start_round()


func _tick_playing(delta: float) -> void:
	if Game.update_round_timer(delta):
		return
	if Game.is_networked() and multiplayer.is_server():
		_state_timer += delta
		if _state_timer >= 1.0:
			_state_timer = 0.0
			Game.sync_round_time.rpc(Game.get_round_time_left())


## Locked since the round ended. After POST the replay starts everywhere; when it is over, unlock and
## go on with the normal round end (board, intermission, next round).
func _tick_killcam(delta: float) -> void:
	_state_timer += delta
	if not _killcam_sent and _state_timer >= Killcam.POST:
		_killcam_sent = true
		Game.killcam.play_final(Game.killcam_pick()) # best trickshot of the round, else the last kill
	if _state_timer >= Killcam.total_time():
		Game.killcam.set_lock(false)
		_match_state = MatchState.ROUND_END
		_state_timer = 0.0


func _tick_round_end(delta: float) -> void:
	_state_timer += delta
	if _state_timer >= Game.ROUND_END_TIME:
		_start_intermission()


func _tick_intermission(delta: float) -> void:
	_state_timer += delta
	if _state_timer >= Game.INTERMISSION_TIME:
		_reset_round()


## Server clock only. Clients get the freeze flag and count the 3 seconds on the HUD.
func _tick_freeze(delta: float) -> void:
	_state_timer += delta
	if _state_timer >= Game.FREEZE_TIME:
		Game.end_freeze()
		_match_state = MatchState.PLAYING
		_state_timer = 0.0
		_match_status("Round started!")
		if Game.is_networked():
			Game.notify_round_started.rpc()


func _start_round() -> void:
	_match_state = MatchState.FREEZE
	_state_timer = 0.0
	Game.start_round()
	_spawn_all_players()
	_fill_bots()
	Game.set_round_frozen(true)
	_match_status("Get ready")


func _spawn_all_players() -> void:
	_respawn_all_pawns()


## Clients own their pawn transforms — must RPC respawn, not only move the server copy.
func _respawn_all_pawns() -> void:
	for n in players_root.get_children():
		var p := n as Player
		if p == null:
			continue
		Game.respawn_pawn(p)


func _enter_play() -> void:
	menu.visible = false
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if get_viewport().gui_get_focus_owner():
		get_viewport().gui_get_focus_owner().release_focus()
	hud.visible = true
	Game.chat_open = false
	Game.pause_open = false
	_disable_menu_camera()


func _open_lobby(status: String) -> void:
	menu.visible = true
	menu.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if has_node("MenuCamera"):
		$MenuCamera.current = true
	_set_status(status)
	if menu.has_method("show_screen"):
		menu.show_screen("lobby")
	_on_lobby_changed()


func _on_lobby_changed() -> void:
	if menu.has_method("refresh_lobby"):
		menu.refresh_lobby(Game.lobby, multiplayer.is_server())


## Lobby closes on every peer. Only the server spawns humans and then the freeze.
func _on_match_starting() -> void:
	Game.in_lobby = false
	_enter_play()
	if not multiplayer.is_server():
		return
	for id in Game.lobby:
		var e: Dictionary = Game.lobby[id]
		_spawn_player(int(id), int(e.get("team", 0)))
	_fill_bots()
	broadcast_pawns()
	_start_round()


func _start_match_from_lobby() -> void:
	if not multiplayer.is_server() or not Game.in_lobby:
		return
	Game.begin_match.rpc()


## Host writes the roster directly. A client asks; the server echoes the new columns.
func _lobby_pick_team(team: int) -> void:
	if menu.has_method("set_team"):
		menu.set_team(team)
	if Game.in_lobby and Game.is_networked():
		if multiplayer.is_server():
			Game.set_lobby_member(1, Game.unique_name(1, Game.player_name), team)
		else:
			Game.request_lobby_team.rpc_id(1, team)
	elif Game.in_lobby:
		Game.set_lobby_member(1, Game.unique_name(1, Game.player_name), team)


func _disable_menu_camera() -> void:
	if has_node("MenuCamera"):
		$MenuCamera.current = false


func _play_locally() -> void:
	MainSessions.play_locally(self)


## #325: Trials. Solo, dezelfde pawn en physics als een match, geen bots en geen matchklok.
## #426: op `map`, of anders de map die in het menu gekozen is; zonder lijnen daar wordt het Townhouses.
func _play_trials(line := -1, map: StringName = &"") -> void:
	MainSessions.start_solo_course(self, Trials.course_map(map if map != &"" else menu.selected_map()))
	_start_trials_run(line)


## #426: de dagelijkse uitdaging: Trials op de lijn van vandaag, met een eigen beste tijd voor de dag.
func _play_daily() -> void:
	var date := Trials.today()
	var pick := Trials.daily_pick(date)
	if pick.is_empty():
		_play_trials()
		return
	MainSessions.start_solo_course(self, StringName(pick["map"]))
	_start_trials_run(int(pick["line"]), date)


## #325: de style-trial: 30 s style op `map`, of anders de map die in het menu gekozen is.
func _play_style(map: StringName = &"") -> void:
	MainSessions.start_solo_course(self, Trials.course_map(map if map != &"" else menu.selected_map()))
	_start_style_trial()


func _start_style_trial() -> void:
	await MainSessions.start_style_trial(self)


## #427: een bewaarde killcam-clip afspelen (menu → Clips).
func _play_clip(path: String) -> bool:
	if not MainSessions.start_clip_view(self, path):
		menu.show_screen("clips")
		return false
	return true


func _on_clip_done() -> void:
	if not clip_view:
		return
	if _quit_after_clip:
		get_tree().quit.call_deferred()
		return
	_stop_clip_view.call_deferred()


func _stop_clip_view() -> void:
	MainSessions.stop_clip_view(self)


## #429: de movement-tutorial. Solo op Townhouses, met de oefenbaan als losse node erbij.
func _play_tutorial() -> void:
	MainSessions.start_solo_course(self)
	_start_tutorial_run()


func _start_tutorial_run() -> void:
	await MainSessions.start_tutorial_run(self)


func _start_trials_run(line: int, daily := "") -> void:
	await MainSessions.start_trials_run(self, line, daily)


func _host_game() -> void:
	MainSessions.host_game(self)


func _on_ports_finished(result: Dictionary) -> void:
	MainNet.on_ports_finished(self, result)


func _close_ports() -> void:
	MainNet.close_ports(self)


func _start_server(port: int, dedicated: bool, map_id: StringName, mode: int) -> void:
	MainSessions.start_server(self, port, dedicated, map_id, mode)


func _connect_to_server() -> void:
	MainSessions.connect_to_server(self)


func _on_connected_to_server() -> void:
	MainSessions.on_connected_to_server(self)


func _on_connection_failed() -> void:
	MainSessions.on_connection_failed(self)


func _on_server_disconnected() -> void:
	print("CLIENT: Server disconnected!")
	if _version_mismatch != "":
		# Bij een versieverschil verbreken beide kanten 0,3 s na het versiepakket. Wint de server die race,
		# dan komt peer_authentication_failed; wint de client, dan alleen dit signaal. Zonder deze tak zag
		# de speler dan "Server left." in plaats van het versievenster.
		_on_peer_authentication_failed(1)
		return
	call_deferred("_drop_to_menu", "Server left.")


func _reset_to_offline() -> void:
	MainSessions.reset_to_offline(self)


func _on_peer_connected(id: int) -> void:
	MainNet.on_peer_connected(self, id)


func _unhandled_input(event: InputEvent) -> void:
	if not hud.visible or Game.chat_open or Game.pause_open:
		return
	if event.is_action_pressed("toggle_mouse"):
		_open_pause()
		get_viewport().set_input_as_handled()


func _open_pause() -> void:
	if pause_ui:
		pause_ui.open()


func _open_change_class() -> void:
	if pause_ui:
		pause_ui.hide_for_overlay()
	class_select.open_change()


## Back to the game either way; a mid-match pick only tells you when it lands.
func _on_class_picked(index: int, queued: bool) -> void:
	if pause_ui:
		pause_ui.close(hud.visible, false)
	elif hud.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if queued:
		hud.show_notice(tr("Class changes at next spawn: %s") % Game.loadouts.class_name_at(index), 3.5)


func _on_loadout_applied(loadout: Dictionary, now: bool) -> void:
	if not now and hud.visible:
		hud.show_notice(tr("Class: %s") % PlayerClasses.summary(loadout), 2.5)


func _resume_game() -> void:
	if pause_ui:
		pause_ui.close()


func _leave_to_menu() -> void:
	MainSessions.leave_to_menu(self)


func _reset_match_state() -> void:
	MainSessions.reset_match_state(self)


func _on_peer_disconnected(id: int) -> void:
	MainNet.on_peer_disconnected(self, id)


func _spawn_player(peer_id: int, team: int = -1) -> void:
	MainSpawn.spawn_player(self, peer_id, team)


func _finish_peer_join(id: int) -> void:
	MainSpawn.finish_peer_join(self, id)


func _after_join_spawn(id: int) -> void:
	MainSpawn.after_join_spawn(self, id)


## Reliable snapshot so late joiners get bots even if the spawner missed them.
func broadcast_pawns() -> void:
	if not Game.is_networked() or not multiplayer.is_server():
		return
	sync_pawns.rpc(MainSpawn.pawn_snapshot(self))


@rpc("authority", "reliable")
func sync_pawns(list: Array) -> void:
	if multiplayer.is_server():
		return
	MainSpawn.apply_pawns(self, list)


## Used by MultiplayerSpawner on every peer. `bot` pawns are always authority 1.
func _spawn_player_node(data: Variant) -> Node:
	return MainSpawn.spawn_player_node(data)


func _pick_respawn(p: Player) -> Transform3D:
	return MainSpawn.pick_respawn(self, p)


func _fill_bots() -> void:
	MainSpawn.fill_bots(self)


func _trim_bots() -> void:
	MainSpawn.trim_bots(self)


func _on_local_player_ready(player: Player) -> void:
	# Late join / dedicated server: we opened the lobby on connect, but the match is already running.
	if Game.in_lobby or menu.visible:
		Game.in_lobby = false
		_enter_play()
	_disable_menu_camera()
	player.make_active_camera()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.bind_player(player)
	DisplayServer.window_set_title("Gevechtspel — %s" % Game.player_name)
	# First spawn of this session: pick a class (auto-assigns after ClassSelect.AUTO_TIME).
	if not Game.loadouts.picked_once and not class_select.is_open():
		class_select.open_initial()


## Clients only mirror the state. The match authority plays the final killcam first, if the round had a kill.
func _on_round_ended(winner_peer_id: int, winner_name: String, _scores: Dictionary) -> void:
	_match_state = MatchState.ROUND_END
	_state_timer = 0.0
	_match_status(tr("Round ended! It's a draw") if Game.is_draw(winner_peer_id) else tr("Round ended! %s wins") % winner_name)
	# The menu's background match skips the replay (it would take the camera) and just loops.
	if Game._is_match_authority() and not Game.final_kill.is_empty() and not _menu_match:
		_match_state = MatchState.KILLCAM
		_killcam_sent = false
		Game.killcam.set_lock(true)


func _start_intermission() -> void:
	_match_state = MatchState.INTERMISSION
	_state_timer = 0.0
	hud.show_intermission()
	Game.notify_intermission()
	_match_status("Intermission...")


func _reset_round() -> void:
	_spawn_i = [0, 0]
	_fill_bots()
	_start_round()


## Match clock messages. The menu's background match keeps them out of the menu status line.
func _match_status(t: String) -> void:
	if not _menu_match:
		_set_status(t)


func _set_status(t: String) -> void:
	if menu:
		menu.set_status(t)
	print(t)
