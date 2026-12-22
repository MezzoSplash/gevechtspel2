class_name MainSessions
extends RefCounted
## #317: het sessiedeel van scripts/main.gd — solo spelen, Trials en tutorial, hosten, joinen en weer
## terug naar het menu. Alle staat blijft op Main (`m`); dit zijn alleen de functies. Main houdt dunne
## wrappers voor elke naam die het menu, een signaal, call_deferred of een check gebruikt.


static func play_locally(m: Node) -> void:
	var menu = m.menu
	m._reset_match_state()
	m._menu_match = false
	Game.is_offline = true
	Game.is_dedicated = false
	Game.player_name = Game.clean_name(menu.player_name())
	Game.preferred_team = menu.selected_team()
	Game.bot_team_base = Game.preferred_team
	Game.set_match_config(
		menu.selected_map(), menu.selected_mode(),
		menu.selected_kills(), float(menu.selected_time_min() * 60), menu.selected_bots(),
		menu.selected_bot_allies(), menu.selected_bot_enemies()
	)
	m._enter_play()
	m._match_state = m.MatchState.WARMUP
	m._state_timer = 0.0
	m._spawn_player(m.multiplayer.get_unique_id(), Game.preferred_team)
	m._fill_bots()


## Solo op `map` (de tutorial: Townhouses) met dezelfde pawn en physics als een match, zonder bots en
## zonder matchklok. Trials (#325, #426 op elke map) en de tutorial (#429) beginnen allebei zo.
static func start_solo_course(m: Node, map: StringName = &"townhouses") -> void:
	m._reset_match_state()
	m._menu_match = false
	Game.is_offline = true
	Game.is_dedicated = false
	Game.trials = true
	Game.player_name = Game.clean_name(m.menu.player_name(), "Player")
	Game.preferred_team = Game.TEAM_A
	Game.bot_team_base = Game.TEAM_A
	Game.map_id = map
	Game.mode = Game.MODE_TDM
	Game.set_match_config(Game.map_id, Game.MODE_TDM, 9999, 3600.0, 0, 0, 0)
	m._enter_play()
	m._spawn_player(m.multiplayer.get_unique_id(), Game.TEAM_A)


static func start_tutorial_run(m: Node) -> void:
	await m.get_tree().physics_frame
	var pawn: Player = m.players_root.get_node_or_null(str(m.multiplayer.get_unique_id())) as Player
	if pawn == null:
		push_warning("Tutorial: geen pawn om aan te hangen")
		Game.trials = false
		return
	var run := Node3D.new()
	run.set_script(load("res://scripts/tutorial_run.gd"))
	run.name = "TutorialRun"
	m.world.add_child(run)
	if not run.setup(m.map_node, pawn, Game.map_id, 0):
		push_warning("Tutorial: kon de les niet opzetten")
		run.queue_free()
		Game.trials = false
		return
	m.tutorial = run
	m.trials = run # de rest van het spel kent alleen `trials` (HUD, pauze, stoppen)
	var layer := CanvasLayer.new()
	layer.set_script(load("res://scripts/hud/tutorial_hud.gd"))
	layer.name = "TutorialHud"
	m.get_node("CanvasLayer").add_child(layer)
	m.tutorial_hud = layer
	layer.bind(run)


## `daily`: de datum als dit de dagelijkse uitdaging is (#426), anders "".
static func start_trials_run(m: Node, line: int, daily := "") -> void:
	# De pawn komt via de spawner binnen; één physics-stap wachten is genoeg.
	await m.get_tree().physics_frame
	var pawn: Player = m.players_root.get_node_or_null(str(m.multiplayer.get_unique_id())) as Player
	if pawn == null:
		push_warning("Trials: geen pawn om aan te hangen")
		Game.trials = false
		return
	var run := Node3D.new()
	run.set_script(load("res://scripts/trials_run.gd"))
	run.name = "TrialsRun"
	m.world.add_child(run)
	if not run.setup(m.map_node, pawn, Game.map_id, line if line >= 0 else 0):
		push_warning("Trials: kon de run niet opzetten")
		run.queue_free()
		Game.trials = false
		return
	m.trials = run
	run.daily = daily
	run.daily_best = Trials.daily_best(daily) if daily != "" else 0
	run.multi_map = true
	# #426: de online ranglijst en de ghost van de wereld-#1 (stil zonder master of met de optie uit).
	var online := TrialsOnline.new()
	online.name = "Online"
	run.online = online
	run.add_child(online)
	# Uitgesteld: het signaal komt uit de invoer van de run, en de nieuwe start ruimt die run op.
	run.map_requested.connect(func(id: StringName) -> void: m.call_deferred("_play_trials", 0, id))
	var layer := CanvasLayer.new()
	layer.set_script(load("res://scripts/hud/trials_hud.gd"))
	layer.name = "TrialsHud"
	m.get_node("CanvasLayer").add_child(layer)
	m.trials_hud = layer
	layer.bind(run)


## #325: de style-trial op de map van start_solo_course. Hangt in dezelfde `trials`/`trials_hud`-plekken
## als een Trials-run, dus de matchklok, de pauze en het stoppen behandelen hem hetzelfde.
static func start_style_trial(m: Node) -> void:
	await m.get_tree().physics_frame
	var pawn: Player = m.players_root.get_node_or_null(str(m.multiplayer.get_unique_id())) as Player
	if pawn == null:
		push_warning("Style-trial: geen pawn om aan te hangen")
		Game.trials = false
		return
	var run := Node3D.new()
	run.set_script(load("res://scripts/style_trial.gd"))
	run.name = "StyleTrial"
	m.world.add_child(run)
	if not run.setup(m, pawn, Game.map_id):
		push_warning("Style-trial: kon de trial niet opzetten")
		run.queue_free()
		Game.trials = false
		return
	m.trials = run
	var layer := CanvasLayer.new()
	layer.set_script(load("res://scripts/hud/style_trial_hud.gd"))
	layer.name = "StyleTrialHud"
	m.get_node("CanvasLayer").add_child(layer)
	m.trials_hud = layer
	layer.bind(run)


static func stop_trials(m: Node) -> void:
	if m.tutorial_hud != null and is_instance_valid(m.tutorial_hud):
		m.tutorial_hud.queue_free()
		m.tutorial_hud = null
	m.tutorial = null
	if m.trials != null and is_instance_valid(m.trials):
		m.trials.queue_free()
	m.trials = null
	if m.trials_hud != null and is_instance_valid(m.trials_hud):
		m.trials_hud.queue_free()
	m.trials_hud = null
	Game.trials = false


## #427: a saved killcam clip in its own map. No pawns, no match clock, no menu: only the killcam player.
## Returns false (and changes nothing) when the clip cannot be read or played.
static func start_clip_view(m: Node, path: String) -> bool:
	var d := KillcamClips.read(path)
	if str(d.get("error", "broken")) != "":
		return false
	m._reset_match_state()
	m._menu_match = false
	Game.is_offline = true
	Game.is_dedicated = false
	Game.map_id = StringName(str(d.map))
	Game.mode = int(d.get("mode", Game.MODE_TDM))
	m._load_map(Game.map_id, false)
	m.menu.visible = false
	m.hud.visible = false
	m._disable_menu_camera()
	m.clip_view = true
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if not Game.killcam.play_clip(d.clip):
		stop_clip_view(m)
		return false
	return true


## Back from a clip to Clips, with the menu backdrop on the map picked in the menu again.
static func stop_clip_view(m: Node) -> void:
	m.clip_view = false
	leave_to_menu(m)
	Game.map_id = m.menu.selected_map()
	Game.mode = m.menu.selected_mode()
	m._load_map(Game.map_id, false)
	if m.menu.has_method("show_screen"):
		m.menu.show_screen("clips")


static func host_game(m: Node) -> void:
	var menu = m.menu
	Game.player_name = Game.clean_name(menu.player_name(), "Host")
	Game.preferred_team = menu.selected_team()
	Game.bot_team_base = Game.preferred_team
	Game.set_match_config(
		menu.selected_map(), menu.selected_mode(),
		menu.selected_kills(), float(menu.selected_time_min() * 60), menu.selected_bots(),
		menu.selected_bot_allies(), menu.selected_bot_enemies()
	)
	m._start_server(menu.host_port(), false, menu.selected_map(), menu.selected_mode())


static func start_server(m: Node, port: int, dedicated: bool, map_id: StringName, mode: int) -> void:
	m._reset_match_state()
	m._menu_match = false
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, Spectator.max_peers(m)) # #431: plus kijkplekken
	if err != OK:
		m._menu_match = true # still in the menu: the background match starts again
		m._set_status(m.tr("Could not host on port %d (err %d)") % [port, err])
		print("SERVER: create_server failed with err %d" % err)
		return
	m.multiplayer.multiplayer_peer = peer
	Game.is_offline = false
	Game.is_dedicated = dedicated
	Game.hosted_port = port # ServerQuery answers info on port + 1
	MainNet.maybe_open_ports(m, port, dedicated) # #425: router-poorten open via UPnP, of eerlijk zeggen dat het niet kan
	print("SERVER: Server started on port %d, dedicated=%s, %s on %s" % [
		port, dedicated, Game.mode_name(), Maps.display_name(Game.map_id)
	])
	if dedicated:
		# No owner on a dedicated server, so it keeps the balanced fill (bot_allies stays -1 and
		# bot_split_active() refuses the split). A listen host was configured by _host_game already,
		# with its per-side numbers - re-applying here would wipe them.
		Game.set_match_config(map_id, mode, Game.last_kills, float(Game.last_time_min * 60), Game.last_bots)
		Engine.max_fps = 60 # headless has no vsync; no need to spin a Pi core on menus/HUD
		m._enter_play()
		m.hud.visible = false
		DisplayServer.window_set_title("Gevechtspel server :%d" % port)
		print("Dedicated server on port ", port)
		m._match_state = m.MatchState.WARMUP
		m._state_timer = 0.0
		m._fill_bots()
		return
	m._open_lobby(m.tr("Hosting on port %d — waiting in lobby.") % port)
	Game.in_lobby = true
	Game.set_lobby_member(1, Game.player_name, Game.preferred_team)


static func connect_to_server(m: Node) -> void:
	var menu = m.menu
	m._reset_match_state()
	m._menu_match = false
	Game.player_name = Game.clean_name(menu.player_name())
	Game.preferred_team = menu.selected_team()
	var ip: String = menu.host_ip()
	var port: int = menu.host_port()
	print("CLIENT: Creating client peer for %s:%d" % [ip, port])
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		m._menu_match = true
		m._set_status(m.tr("Connect failed to start (err %d)") % err)
		print("CLIENT: create_client failed with err %d" % err)
		return
	m.multiplayer.multiplayer_peer = peer
	Game.is_offline = false
	Game.is_dedicated = false
	m._set_status(m.tr("Connecting to %s:%d …") % [ip, port])
	print("CLIENT: multiplayer_peer set, waiting for connection...")


static func on_connected_to_server(m: Node) -> void:
	var menu = m.menu
	print("CLIENT: Connected to server!")
	Game.remember_server(menu.host_ip(), menu.host_port())
	menu.refresh_recent_servers()
	DisplayServer.window_set_title("Gevechtspel — %s" % Game.player_name)
	Game.in_lobby = true
	if Spectator.watching(m): # #431: geen naam, dus geen lobbylid en geen pawn
		m._open_lobby("Connected as spectator — waiting for the match.")
		return
	m._open_lobby("Connected — waiting for host to start.")
	Game.submit_display_name.rpc_id(1, Game.player_name, Game.preferred_team)


static func on_connection_failed(m: Node) -> void:
	print("CLIENT: Connection failed!")
	m.call_deferred("_reset_to_offline")
	m._set_status("Connection failed. Is the host running, and is the port free?")
	m.menu.visible = true
	m.menu.mouse_filter = Control.MOUSE_FILTER_STOP
	m.hud.visible = false
	Game.is_offline = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if m.has_node("MenuCamera"):
		m.get_node("MenuCamera").current = true


## Failed connect: back to a valid offline peer (id 1), outside the multiplayer signal.
static func reset_to_offline(m: Node) -> void:
	if m.multiplayer.multiplayer_peer:
		m.multiplayer.multiplayer_peer.close()
	m.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	m._reset_match_state()
	Game.is_offline = true
	m._menu_match = true


static func leave_to_menu(m: Node) -> void:
	var menu = m.menu
	m._leaving = true
	if m.pause_ui:
		m.pause_ui.close(false)
	if m.multiplayer.multiplayer_peer:
		m.multiplayer.multiplayer_peer.close()
	# Not null: a null peer makes get_unique_id() 0 (+ an error every frame) and solo would spawn pawn "0".
	m.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	m._reset_match_state()
	Spectator.stop_joining(m)
	Game.is_offline = true
	Game.is_dedicated = false
	m._menu_match = true
	m.hud.visible = false
	menu.visible = true
	menu.mouse_filter = Control.MOUSE_FILTER_STOP
	if menu.has_method("show_screen"):
		menu.show_screen("home")
	if m.has_node("MenuCamera"):
		m.get_node("MenuCamera").current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	m._leaving = false


## Ends whatever match runs here, in any state (menu background match, a session being left):
## pawns, match clock, final killcam lock, round freeze, scores, grenades, HUD. Play, Host and Join
## all start from this, so a background round that was in its killcam, round end or intermission
## can never leave the real game locked (killcam_active) or stuck in an old state.
static func reset_match_state(m: Node) -> void:
	Pickups.clear() # pickups die with the match (#144)
	Spectator.reset_of(m) # #431: kijkcamera en HUD terug
	m.clip_view = false # #427: before the killcam reset below, so its clip_done is not taken as "back"
	if m.class_select:
		m.class_select.close_silently()
	m.get_tree().paused = false
	Game.pause_open = false
	Game.chat_open = false
	var players_root: Node3D = m.players_root
	for c in players_root.get_children():
		players_root.remove_child(c) # gone at once: no team counts or names shared with the new pawns
		c.queue_free()
	Game.hosted_port = 0
	MainNet.close_ports(m) # #425: de router-poorten weer dicht als wij geen host meer zijn
	stop_trials(m)
	Game.reset_session() # also ends a running killcam replay and clears killcam_active / round_frozen
	Game.stop_round_sting()
	m._bot_id_counter = -1
	m._spawn_i = [0, 0]
	m._recent_spawns.clear()
	# #575: closing the session drops every peer without a leave signal. _attempts and _blocks stay: a
	# cooldown must not end because the host starts again.
	m._live_per_ip.clear()
	m._ip_of_peer.clear()
	m._addr_of_peer.clear()
	m._join_at.clear()
	m._match_state = m.MatchState.WARMUP
	m._state_timer = 0.0
	m._killcam_sent = false
	m.hud.reset_session()
