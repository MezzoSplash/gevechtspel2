class_name Lobby
extends RefCounted
## Lobby, joining and chat (#106): participants and names (clean, unique, pending), lobby roster,
## join/leave notices, chat relay. Static helpers on the Game autoload `game`; Game keeps the state and every @rpc.


## Trimmed to NAME_MAX, one line. Used for every name that reaches the scoreboard.
static func clean_name(game: GameState, n: String, fallback: String = "Player") -> String:
	n = n.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	if n.length() > game.NAME_MAX:
		n = n.substr(0, game.NAME_MAX).strip_edges()
	return n if n != "" else fallback


## Server: `n` cleaned and made unique among connected players, bots and lobby rows,
## case-insensitive. A taken name gets " (2)", " (3)", ... `peer_id`'s own current name never counts.
static func unique_name(game: GameState, peer_id: int, n: String) -> String:
	n = clean_name(game, n)
	var taken := {}
	for other in game.scores:
		if int(other) != peer_id:
			taken[str(game.scores[other].get("name", "")).to_lower()] = true
	for other in game.lobby:
		if int(other) != peer_id:
			taken[str(game.lobby[other].get("name", "")).to_lower()] = true
	for other in game.pending_names:
		if int(other) != peer_id:
			taken[str(game.pending_names[other]).to_lower()] = true
	for node in game.get_tree().get_nodes_in_group("player"):
		var p := node as Player
		if p != null and p.peer_id != peer_id:
			taken[p.display_name.to_lower()] = true
	if not taken.has(n.to_lower()):
		return n
	var i := 2
	while true:
		var suffix := " (%d)" % i
		var cand := n.substr(0, game.NAME_MAX - suffix.length()).strip_edges() + suffix
		if not taken.has(cand.to_lower()):
			return cand
		i += 1
	return n


## Our name as the server resolved it (e.g. "Gianni (2)"), else the typed one.
static func local_resolved_name(game: GameState) -> String:
	var me := game.multiplayer.get_unique_id() if game.is_networked() else 1
	if game.scores.has(me):
		return str(game.scores[me].get("name", game.player_name))
	if game.lobby.has(me):
		return str(game.lobby[me].get("name", game.player_name))
	return game.player_name


## Name a joining peer sent before its pawn existed, or `fallback`.
static func take_pending_name(game: GameState, peer_id: int, fallback: String) -> String:
	if game.pending_names.has(peer_id):
		var n: String = game.pending_names[peer_id]
		game.pending_names.erase(peer_id)
		return n
	return fallback


## The pawn's display name, else "Bot N" for a bot id or "Player".
static func display_name_for(game: GameState, peer_id: int) -> String:
	var killer := game.player_for_peer(peer_id)
	if killer:
		return killer.display_name
	if peer_id < 0:
		return "Bot %d" % abs(peer_id)
	return "Player"


## Called when a pawn spawns (and for a killer without a row). `team` is the pawn's, so it always
## wins over a row made earlier by apply_display_name, and the fix is synced to everyone.
static func register_participant(game: GameState, peer_id: int, n: String, team: int = 0) -> void:
	if game.scores.has(peer_id):
		var existing: String = str(game.scores[peer_id].name)
		var incoming_placeholder := n == "" or n == "Player"
		var keep_existing := existing != "" and existing != "Player"
		var new_name := existing if n == "" or (incoming_placeholder and keep_existing) else n
		if new_name == existing and int(game.scores[peer_id].get("team", -1)) == team:
			return
		game._apply_score(peer_id, int(game.scores[peer_id].kills), new_name, team)
		if game.is_networked() and game.multiplayer.is_server():
			game.sync_score.rpc(peer_id, int(game.scores[peer_id].kills), new_name, team)
		return
	game._apply_score(peer_id, 0, n, team)
	if game.is_networked() and game.multiplayer.is_server():
		game.sync_score.rpc(peer_id, 0, n, team)


## Server: adds or updates one peer in the lobby roster and syncs it.
static func set_lobby_member(game: GameState, peer_id: int, n: String, team: int) -> void:
	if not game._is_match_authority():
		return
	game.lobby[peer_id] = {"name": n, "team": clampi(team, game.TEAM_A, game.TEAM_B)}
	push_lobby(game)


## Server: removes a peer from the lobby roster and syncs it.
static func remove_lobby_member(game: GameState, peer_id: int) -> void:
	# #575: the name stayed reserved, so whoever came back was "Gianni (2)" next to nobody.
	game.pending_names.erase(peer_id)
	game.pending_teams.erase(peer_id)
	if not game.lobby.has(peer_id):
		return
	game.lobby.erase(peer_id)
	if game._is_match_authority():
		push_lobby(game)


## Server: sends the whole lobby roster to everyone.
static func push_lobby(game: GameState) -> void:
	game.lobby_changed.emit()
	if game.is_networked() and game.multiplayer.is_server():
		game.sync_lobby.rpc(game.lobby)


## Server: "X joined/left" notice on every machine.
static func announce_presence(game: GameState, player_name: String, joined: bool, team: int) -> void:
	if not game._is_match_authority():
		return
	game.presence.emit(player_name, joined, team)
	if game.is_networked():
		game.sync_presence.rpc(player_name, joined, team)


## All-chat. Clients send to the server; host stamps name/team and broadcasts.
static func send_chat(game: GameState, text: String) -> void:
	text = text.strip_edges()
	if text.length() > game.CHAT_MAX:
		text = text.substr(0, game.CHAT_MAX)
	if text == "":
		return
	if not game.is_networked():
		deliver_chat(game, game.player_name, game._local_team(), text)
		return
	if game.multiplayer.is_server():
		relay_chat(game, game.multiplayer.get_unique_id(), text)
	else:
		game.submit_chat.rpc_id(1, text)


## Never trust the client for the display name — look up the pawn / scoreboard.
static func relay_chat(game: GameState, peer_id: int, text: String) -> void:
	var p := game.player_for_peer(peer_id)
	var n := display_name_for(game, peer_id)
	var team := 0
	if p:
		n = p.display_name
		team = p.team_id
	elif game.scores.has(peer_id):
		n = str(game.scores[peer_id].name)
		team = int(game.scores[peer_id].get("team", 0))
	game.broadcast_chat.rpc(n, team, text)


## Puts one chat line on this machine's HUD.
static func deliver_chat(game: GameState, n: String, team: int, text: String) -> void:
	game.chat_message.emit(n, team, text)


## Scoreboard and lobby follow the profile name. Clients ask the server (submit_display_name), the host
## writes it straight into the roster. Called from set_player_name, so every rename goes through here.
static func push_live_name(game: GameState) -> void:
	if not game.is_inside_tree() or game.is_dedicated:
		return
	var peer := 1
	if game.is_networked():
		peer = game.multiplayer.get_unique_id()
		if not game.multiplayer.is_server():
			var peer_obj := game.multiplayer.multiplayer_peer
			if peer_obj != null and peer_obj.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				game.submit_display_name.rpc_id(1, game.player_name)
				game._retitle()
			return
	var n := game.unique_name(peer, game.player_name)
	if game.in_lobby:
		game.pending_names[peer] = n
		var team := game.preferred_team
		if game.lobby.has(peer):
			team = int(game.lobby[peer].get("team", team))
		game.set_lobby_member(peer, n, team)
		game._retitle()
		return
	if game.player_for_peer(peer) != null or game.scores.has(peer):
		if game.is_networked():
			game.apply_display_name.rpc(peer, n)
		else:
			game.apply_display_name(peer, n)
		game._retitle()


## The peer whose RPC is running (the server itself for a local call).
static func sender(game: GameState) -> int:
	var peer := game.multiplayer.get_remote_sender_id()
	return peer if peer != 0 else game.multiplayer.get_unique_id()


## Server (submit_display_name): the asking peer's name, made unique, and its team pick. In the lobby
## it becomes a lobby row; in a match every machine is told (apply_display_name).
static func submit_name(game: GameState, n: String, team: int) -> void:
	if not game.multiplayer.is_server():
		return
	var peer := sender(game)
	n = unique_name(game, peer, n)
	game.pending_names[peer] = n
	if team == game.TEAM_A or team == game.TEAM_B:
		game.pending_teams[peer] = team
	if game.in_lobby:
		set_lobby_member(game, peer, n, int(game.pending_teams.get(peer, game.preferred_team)))
		return
	game.apply_display_name.rpc(peer, n)


## Every machine (apply_display_name): the pawn shows the name and the scoreboard row keeps its kills
## and team.
static func apply_name(game: GameState, peer_id: int, n: String) -> void:
	var p := game.player_for_peer(peer_id)
	var team := int(game.pending_teams.get(peer_id, 0))
	var kills := 0
	if game.scores.has(peer_id):
		kills = int(game.scores[peer_id].kills)
		team = int(game.scores[peer_id].get("team", team))
	if p:
		p.set_display_name(n)
		team = p.team_id
	game._apply_score(peer_id, kills, n, team)


## This machine's profile name: cleaned, saved, pushed to a running match, and the menu told.
static func set_player_name(game: GameState, n: String) -> void:
	var cleaned := clean_name(game, n)
	if cleaned == game.player_name:
		return
	game.player_name = cleaned
	game.profile_name = cleaned
	game.save_settings()
	push_live_name(game)
	game.local_name_changed.emit(game.player_name)


## Server (submit_chat): trimmed to CHAT_MAX, empty lines dropped, then relayed.
static func submit_chat(game: GameState, text: String) -> void:
	if not game.multiplayer.is_server():
		return
	text = text.strip_edges()
	if text.length() > game.CHAT_MAX:
		text = text.substr(0, game.CHAT_MAX)
	if text == "":
		return
	relay_chat(game, sender(game), text)


## Server (request_lobby_team): a lobby row switches side.
static func request_team(game: GameState, team: int) -> void:
	if not game.multiplayer.is_server() or not game.in_lobby:
		return
	var peer := sender(game)
	if not game.lobby.has(peer):
		return
	game.lobby[peer].team = clampi(team, game.TEAM_A, game.TEAM_B)
	game.pending_teams[peer] = int(game.lobby[peer].team)
	push_lobby(game)
