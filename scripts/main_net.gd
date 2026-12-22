class_name MainNet
extends RefCounted
## #317: het netwerkdeel van scripts/main.gd — de versie-handshake, join/leave van peers met de
## IP-begrenzing, en de router-poorten (#425). Alle staat blijft op Main (`m`); dit zijn alleen de
## functies. Main houdt dunne wrappers voor elke naam die een signaal, call_deferred of check gebruikt.

## Testhaak voor tools/net_ip_limit.sh; zie limit_ip.
const TEST_PUBLIC_IP := "203.0.113.9"


## ENet auth step: both sides send NET_VERSION before the peer counts as connected.
## A mismatch never reaches the lobby or the RPCs (whose ids shift between versions).
static func setup_version_auth(m: Node) -> void:
	var sm := m.multiplayer as SceneMultiplayer
	if sm == null:
		return
	sm.auth_callback = m._on_auth_data
	sm.auth_timeout = 5.0
	sm.peer_authenticating.connect(m._on_peer_authenticating)
	sm.peer_authentication_failed.connect(m._on_peer_authentication_failed)


## #431: een client die komt kijken zet "|spectate" achter zijn versie; de server stuurt alleen de versie.
static func on_peer_authenticating(m: Node, id: int) -> void:
	var s := Spectator.of(m)
	var watch := s != null and s.joining and not m.multiplayer.is_server()
	(m.multiplayer as SceneMultiplayer).send_auth(id, Spectator.auth_token(watch).to_utf8_buffer())


static func on_auth_data(m: Node, id: int, data: PackedByteArray) -> void:
	var sm := m.multiplayer as SceneMultiplayer
	var auth := Spectator.parse_auth(data.get_string_from_utf8())
	var theirs: String = auth.v
	if theirs == Game.NET_VERSION:
		var s := Spectator.of(m)
		if s and bool(auth.watch) and m.multiplayer.is_server():
			s.wants[id] = true # on_peer_connected geeft hem een kijkerplaats in plaats van een pawn
		sm.complete_auth(id)
		return
	print(NetLog.reject_line(id, peer_addr(m, id), "version mismatch: theirs %s, ours %s (build %s)" % [theirs, Game.NET_VERSION, Game.build_version()]))
	if not m.multiplayer.is_server():
		m._version_mismatch = theirs
	# Not right away: our own version packet must still reach them, so they can show the mismatch too.
	var link := m.multiplayer.multiplayer_peer
	m.get_tree().create_timer(0.3).timeout.connect(func() -> void:
		if m.multiplayer.multiplayer_peer == link and link.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
			sm.disconnect_peer(id)
	)


static func on_peer_authentication_failed(m: Node, id: int) -> void:
	print("NET: authentication failed for peer %d" % id)
	if m.multiplayer.is_server():
		return
	var why := Language.t("Could not join: the server sent no protocol version (perhaps a much older build).")
	var server_v: String = m._version_mismatch
	if server_v != "":
		why = Language.t("Cannot join: protocol version %s against %s, see the window.") % [Game.NET_VERSION, server_v]
	m._version_mismatch = ""
	# Deferred: swapping multiplayer_peer inside a SceneMultiplayer signal crashes the engine.
	m.call_deferred("_drop_to_menu", why)
	if server_v != "":
		m.call_deferred("_show_version_dialog", server_v)


## Menu pop-up for a refused join: both protocols, both builds when the info query knows them, and
## the reason, with a download button when we are the older side.
static func show_version_dialog(m: Node, server_v: String) -> void:
	var menu = m.menu
	if menu == null:
		return
	var addr := "%s:%d" % [menu.host_ip(), menu.host_port()]
	VersionNotice.show(menu, Game.NET_VERSION, server_v, Game.build_version(), menu.server_build(addr))


## #425: opent de poorten op de router zodat een vriend kan joinen zonder zelf te forwarden. Het
## zoeken naar de router en het mappen gebeuren in een thread: het spel blijft draaien en de statusregel
## zegt eerst dat we bezig zijn. Lukt het niet, dan noemt de melding wat je moet forwarden. Op een
## dedicated server slaan we het over: die hoort echte forwarding te hebben.
static func maybe_open_ports(m: Node, port: int, dedicated: bool) -> void:
	if not PortForward.wants_upnp(dedicated, port):
		return
	close_ports(m)
	var pf := PortForward.new()
	m._port_forward = pf
	pf.name = "PortForward"
	m.add_child(pf)
	pf.finished.connect(m._on_ports_finished)
	m._set_status("Opening router ports...")
	pf.open_async(port)


static func on_ports_finished(m: Node, result: Dictionary) -> void:
	if m._port_forward == null:
		return # intussen gestopt; de poorten zijn dan al opgeruimd
	m._set_status(PortForward.status_text(result))
	print("UPNP: ", PortForward.status_text(result))


static func close_ports(m: Node) -> void:
	if m._port_forward == null:
		return
	# De node ruimt zichzelf op: loopt de thread nog, dan doet hij dat pas nadat hij de poorten die hij
	# net opende weer heeft verwijderd. Hier vrijgeven zou die opruiming wegvallen.
	m._port_forward.close()
	m._port_forward = null


## Het adres van een peer, voor het logbestand: één keer opzoeken bij join en leave.
static func peer_addr(m: Node, id: int) -> String:
	var p: MultiplayerPeer = m.multiplayer.multiplayer_peer
	if p is ENetMultiplayerPeer and id != 1:
		var enet := p as ENetMultiplayerPeer
		# Een peer die net weg is staat niet meer in multiplayer.get_peers(), maar get_peer(id) geeft dan
		# nog een object zonder ENet-peer eronder; daarop een adres opvragen geeft een engine-error.
		# Dus eerst kijken of hij nog verbonden is.
		if not m.multiplayer.get_peers().has(id):
			return "unknown"
		var peer := enet.get_peer(id)
		if peer == null:
			return "unknown"  # al weg na een disconnect: de leave-regel moet niet crashen
		return "%s:%d" % [peer.get_remote_address(), peer.get_remote_port()]
	return "local"


## Alleen het adres zonder poort, zodat twee poorten van dezelfde host één adres zijn.
## Met GSP_IP_LIMIT_TEST_PUBLIC=1 telt een lokaal adres als één publiek adres: alleen voor
## tools/net_ip_limit.sh, want op deze machine is elke verbinding loopback, LAN of tailnet en die
## worden volgens het productbeleid nooit begrensd — zonder deze haak valt de weigering niet uit te
## lokken. De variabele staat nooit op een echte server.
static func limit_ip(m: Node, addr: String) -> String:
	var ip := NetGuard.ip_of(addr)
	if m._force_public_test and ip != "local" and NetGuard.is_private(ip):
		return TEST_PUBLIC_IP
	return ip


## Late join: defer so MultiplayerSpawner can replicate existing pawns first.
static func on_peer_connected(m: Node, id: int) -> void:
	if not m.multiplayer.is_server():
		print("CLIENT: Peer connected: %d" % id) # 1 is the host; others are fellow clients
		return
	var addr := peer_addr(m, id)
	m._addr_of_peer[id] = addr # ook voor een geweigerde peer: de leave-regel houdt zo zijn adres
	var ip := limit_ip(m, addr)
	var now := Time.get_unix_time_from_system()
	NetGuard.note_attempt(ip, m._attempts, m._blocks, now, m._window_s)
	var refuse := NetGuard.reason_to_refuse(ip, m._live_per_ip, m._attempts, m._blocks, now)
	var spec := Spectator.of(m)
	var watch := spec != null and spec.wants.has(id)
	if refuse == "" and spec != null:
		# #431: tien spelers en `slots` kijkers; de ENet-limiet is de som, dus hier per soort.
		var c := spec.counts(m.multiplayer.get_peers(), id)
		refuse = Spectator.refuse_reason(watch, c.x, c.y, spec.slots)
	if refuse != "":
		if spec:
			spec.wants.erase(id)
		print(NetLog.reject_line(id, addr, refuse))
		var link: MultiplayerPeer = m.multiplayer.multiplayer_peer
		m.get_tree().create_timer(0.15).timeout.connect(func() -> void:
			if m.multiplayer.multiplayer_peer == link and link.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
				drop_peer(m, id)
		)
		return
	# Pas na de acceptatie: een geweigerde peer komt nooit in de boekhouding, dus zijn leave kan de
	# teller van een ander adres niet verlagen (dat was de bypass).
	NetGuard.note_join(id, ip, m._live_per_ip, m._ip_of_peer)
	m._addr_of_peer[id] = addr
	m._join_at[id] = now
	print(NetLog.join_line(id, addr, Game.build_version(), Game.NET_VERSION,
		m.multiplayer.get_peers().size() + 1))
	if id == 1:
		return
	# Map + mode first, so the client loads the right arena before its pawn and the bots arrive.
	Game.sync_match_config.rpc_id(id, String(Game.map_id), Game.mode, Game.kill_limit, Game.round_time)
	Pickups.sync_to_peer(Game, id) # after the config, same channel: the pads exist by the time it lands
	if watch:
		spec.admit(m, id) # #431: geen pawn en geen bot minder
		return
	if Game.in_lobby:
		return
	m.call_deferred("_finish_peer_join", id)


## Server: cut a peer off. Through SceneMultiplayer, not the ENet link: the link keeps the peer in get_peers()
## until its goodbye is answered, and every broadcast in that time (pings, poses) logs "Unable to send packet
## on channel …" (#576). This way it is out of the list at once, but then peer_disconnected does not come here
## any more (the other clients do hear it), so the leave is handled right away.
static func drop_peer(m: Node, id: int) -> void:
	if not m.multiplayer.get_peers().has(id):
		return # gone by itself in the meantime
	(m.multiplayer as SceneMultiplayer).disconnect_peer(id)
	m._on_peer_disconnected(id)


static func on_peer_disconnected(m: Node, id: int) -> void:
	# #575: de boekhouding per adres eerst, in elke toestand. Hij stond onder de lobby-return, dus wie vier
	# keer uit de lobby wegging hield alle plekken van zijn adres bezet tot de host opnieuw startte.
	NetGuard.note_leave(id, m._live_per_ip, m._ip_of_peer)
	var joined_at := float(m._join_at.get(id, 0.0))
	var join_addr := str(m._addr_of_peer.get(id, ""))
	m._join_at.erase(id)
	m._addr_of_peer.erase(id)
	if m._leaving:
		return
	Game.rpc_forget(id)
	var spec := Spectator.of(m)
	var watcher := spec != null and spec.is_watcher(id)
	if spec:
		spec.forget(id)
	if Game.in_lobby:
		Game.remove_lobby_member(id)
		return
	# Clients only mirror: the spawner despawns the pawn and the server syncs the score removal.
	if not m.multiplayer.is_server():
		return
	var secs := NetLog.duration_s(joined_at) if joined_at > 0.0 else 0.0
	# Het adres van de join, niet opnieuw opzoeken: na een disconnect is de peer meestal al weg en gaf
	# dat "unknown", waardoor de teller nooit zakte en een adres na 4 joins voorgoed vol zat.
	var leave_addr := join_addr if join_addr != "" else peer_addr(m, id)
	var meter := ClaimMeter.take(id)
	if not meter.is_empty():
		var wms := maxi(int(meter["t1"]) - int(meter["t0"]), 1)
		var win := maxf(float(wms) / 1000.0, 0.001)
		print(NetLog.claim_accepted_line(id, float(meter["h"]), float(meter["v"]), win, float(meter["cap"]), int(meter["n"]), wms))
	print(NetLog.leave_line(id, leave_addr, secs, Game._display_name_for(id)))
	if watcher:
		return # #431: een kijker had geen pawn, geen rij en geen aankondiging
	# #575: alleen wie een pawn had is door iemand gezien. Een geweigerde verbinding, of een speler die al
	# weg was voordat hij spawnde, gaf anders "Player left" zonder dat er iemand was binnengekomen.
	var pawn := m.players_root.get_node_or_null(str(id)) as Player
	if pawn:
		pawn.queue_free()
		Game.announce_presence(pawn.display_name, false, pawn.team_id)
	Game.clear_peer_hp(id)
	# Bots are not in the spawner's replication (Sync visibility off): send the new roster.
	m.broadcast_pawns.call_deferred()
	# #141: flush the correction summary only after the pawn is freed. Flushing before let a correction
	# that was still in flight for that frame land after the summary, which made the client count one
	# more than the server logged ("client saw 5, the server logged 4").
	var corr_line := CorrectionLog.flush(id)
	if corr_line != "":
		print(corr_line)
