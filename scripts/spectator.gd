class_name Spectator
extends Node3D
## #431: een match bekijken zonder mee te spelen. Main heeft deze node als "Spectate" in main.tscn,
## dus het pad (/root/Main/Spectate) is op server en client gelijk en de RPC's hieronder werken.
##
## Server: een peer die bij de versie-handshake "|spectate" meestuurt (MainNet.on_auth_data) krijgt
## geen pawn, telt niet mee voor teams of de botvulling (die tellen pawns) en neemt een kijkerplaats in
## (`--spectators N`, standaard 2). De server onthoudt wie hij volgt, zodat de combo van die speler naar
## de kijker gaat (ComboLedger.send → forward_combo).
##
## Client: na de join (of als de lobby start) wordt de HUD een kijkers-HUD: klok, kill feed, scorebord
## (Tab), minimap en de combo van wie je volgt; HP, wapens, streaks en vizier gaan weg. Besturing:
## Fire = volgende speler, Aim = vorige, Reload = andere camera (3e persoon, 1e persoon, vrij). Vrije
## camera: lopen om te vliegen, Jump omhoog, Crouch omlaag, Sprint sneller, muis of rechterstick kijkt.

enum View { THIRD, FIRST, FREE }
const VIEW_NAMES := ["3RD PERSON", "1ST PERSON", "FREE CAM"]
const SLOTS_DEFAULT := 2
const PLAYERS_MAX := 10 # spelers per server, zoals de oude ENet-limiet van tien clients
const FIRST_AHEAD := 0.3 # m voor het oog: zo zit de camera niet in het eigen hoofd van de speler
const FREE_SPEED := 9.0 # m/s
const FREE_FAST := 2.6 # × met Sprint
const DEAD_SWITCH := 2.0 # s: in Defuse (geen respawn) gaat de camera daarna naar een levende speler

var slots := SLOTS_DEFAULT # server: kijkerplaatsen (--spectators N)
var joining := false # client: de volgende verbinding komt kijken (knop Watch of --spectate)
var active := false # client: we kijken nu
var view := View.THIRD
var target: Player
var cam: Camera3D
var watchers := {} # server: peer van een kijker -> peer die hij volgt (0 = niemand)
var wants := {} # server: peers die bij de handshake vroegen om te kijken, tot hun join
var _dead_t := 0.0
var _snap := true # de 3e-persooncamera springt bij een nieuwe speler meteen naar zijn plek
var _yaw := 0.0
var _pitch := 0.0
var _hidden: Array[CanvasItem] = [] # HUD-delen die wij verborgen, om ze terug te zetten
var _banner: Label
var _hint: Label


func _ready() -> void:
	add_to_group("spectate")
	cam = Camera3D.new()
	cam.name = "SpectateCam"
	cam.far = 700.0
	cam.near = 0.05
	add_child(cam)
	var args := LaunchArgs.parse(OS.get_cmdline_user_args())
	if int(args.get("spectators", -1)) >= 0:
		slots = clampi(int(args.spectators), 0, 32)
	joining = bool(args.get("spectate", false))
	var menu := get_parent().get_node_or_null("CanvasLayer/Menu")
	if menu:
		if menu.has_signal("spectate_pressed"):
			menu.spectate_pressed.connect(_on_watch_pressed)
		# Vóór Main verbonden: Join zet eerst `joining` uit, daarna verbindt Main.
		menu.connect_pressed.connect(func() -> void: joining = false)
	Game.match_starting.connect(_on_match_starting)


static func of(m: Node) -> Spectator:
	return m.get_node_or_null("Spectate") as Spectator if m else null


## ENet-plekken: spelers plus kijkers (#431).
static func max_peers(m: Node) -> int:
	var s := of(m)
	return PLAYERS_MAX + (s.slots if s else 0)


## Verbindt deze client als kijker?
static func watching(m: Node) -> bool:
	var s := of(m)
	return s != null and s.joining


static func stop_joining(m: Node) -> void:
	var s := of(m)
	if s:
		s.joining = false


static func reset_of(m: Node) -> void:
	var s := of(m)
	if s:
		s.reset()


# --- handshake en plaatsen (server) -----------------------------------------------------------

## Wat een client bij de versie-handshake stuurt: de versie, en "|spectate" als hij komt kijken.
static func auth_token(watch: bool) -> String:
	return Game.NET_VERSION + ("|spectate" if watch else "")


## {"v": versie, "watch": bool} uit wat een peer bij de handshake stuurde.
static func parse_auth(raw: String) -> Dictionary:
	var parts := raw.split("|")
	return {"v": parts[0], "watch": parts.size() > 1 and parts[1] == "spectate"}


## Waarom een nieuwe peer niet binnen mag ("" = welkom). `players` en `spectators` tellen de peers
## die al binnen zijn, zonder de nieuwe.
static func refuse_reason(watch: bool, players: int, spectators: int, max_spectators: int) -> String:
	if watch and spectators >= max_spectators:
		return "spectator slots full (%d)" % max_spectators
	if not watch and players >= PLAYERS_MAX:
		return "server full (%d players)" % PLAYERS_MAX
	return ""


## Server: hoeveel clients spelen en hoeveel kijken, zonder `except`.
func counts(peers: Array, except: int) -> Vector2i:
	var out := Vector2i.ZERO
	for id in peers:
		if int(id) == except:
			continue
		if watchers.has(int(id)):
			out.y += 1
		else:
			out.x += 1
	return out


func is_watcher(id: int) -> bool:
	return watchers.has(id)


## Server: een kijker is binnen. Geen pawn, geen bot minder; wel de stand, de pawns en de HP van iedereen.
func admit(m: Node, id: int) -> void:
	wants.erase(id)
	watchers[id] = 0
	print("NET: peer %d watches (%d/%d spectator slots)" % [id, watchers.size(), slots])
	if Game.in_lobby:
		return # de lobby start (begin_match) zet de kijker zelf in de kijkstand
	var join_id := id
	get_tree().create_timer(0.2).timeout.connect(func() -> void:
		if not watchers.has(join_id) or not m.multiplayer.get_peers().has(join_id):
			return
		Game.send_match_state(join_id)
		m.broadcast_pawns()
		MatchFlow.send_vitals(Game, join_id)
		start_watching.rpc_id(join_id)
	)


func forget(id: int) -> void:
	watchers.erase(id)
	wants.erase(id)


## ComboLedger.send: de combo van `peer_id` ook naar elke kijker die hem volgt.
static func forward_combo(game: Node, peer_id: int, args: Array) -> void:
	if not game.is_networked() or not game.multiplayer.is_server():
		return
	var s := game.get_tree().get_first_node_in_group("spectate") as Spectator
	if s == null or s.watchers.is_empty():
		return
	for w in s.watchers:
		if int(s.watchers[w]) == peer_id:
			s.watched_combo.rpc_id(int(w), peer_id, args)


@rpc("any_peer", "call_remote", "reliable", 0)
func request_follow(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var from := multiplayer.get_remote_sender_id()
	if not watchers.has(from) or not Game.rpc_allowed(&"follow", RpcGuard.FOLLOW_PER_SEC, RpcGuard.FOLLOW_BURST):
		return
	if int(watchers[from]) != peer_id:
		print("NET: spectator %d follows %d" % [from, peer_id])
	watchers[from] = peer_id


@rpc("authority", "call_remote", "reliable", 0)
func start_watching() -> void:
	begin()


@rpc("authority", "call_remote", "reliable", 2)
func watched_combo(peer_id: int, args: Array) -> void:
	if not active or target == null or not is_instance_valid(target) or target.peer_id != peer_id or args.size() < 6:
		return
	var hud := _hud()
	if hud == null:
		return
	if hud.combo_meter == null:
		hud.combo_meter = ComboMeter.new()
		hud.combo_meter.sfx_log = hud.combo_sfx_log
		hud.add_child(hud.combo_meter)
	hud.combo_meter.on_combo_changed(int(args[0]), float(args[1]), float(args[2]), str(args[3]).left(120), str(args[4]), int(args[5]))


# --- kijken (client) ---------------------------------------------------------------------------

func _on_watch_pressed() -> void:
	joining = true
	get_parent()._connect_to_server()


func _on_match_starting() -> void:
	if joining and Game.is_networked() and not multiplayer.is_server():
		begin()


## De kijkstand aan: menu weg, HUD als kijkers-HUD, camera van ons.
func begin() -> void:
	if active:
		return
	var m := get_parent()
	active = true
	Game.in_lobby = false
	m._enter_play()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	DisplayServer.window_set_title("Gevechtspel — %s" % tr("Spectating"))
	_dress_hud(true)
	view = View.THIRD
	target = null
	_pick(0)
	cam.fov = Game.fov
	cam.current = true
	print("CLIENT: spectating")


## Terug naar het menu of een nieuwe sessie: alles van de kijkstand weg.
func reset() -> void:
	if active:
		_dress_hud(false)
	active = false
	target = null
	watchers.clear()
	wants.clear()
	cam.current = false
	_dead_t = 0.0


func _hud() -> Hud:
	return get_parent().get_node_or_null("CanvasLayer/Hud") as Hud


## Speler-HUD weg (HP, wapens, streaks, vizier) en de kijkregels erbij; `on` false zet alles terug.
func _dress_hud(on: bool) -> void:
	var hud := _hud()
	var class_btn := get_parent().get_node_or_null("CanvasLayer/Pause/Center/Buttons/ClassButton") as CanvasItem
	if class_btn:
		class_btn.visible = not on
	if hud == null:
		return
	if not on:
		for c in _hidden:
			if is_instance_valid(c):
				c.visible = true
		_hidden.clear()
		for l in [_banner, _hint]:
			if l and is_instance_valid(l):
				l.queue_free()
		_banner = null
		_hint = null
		return
	for path in ["HpCorner", "WeaponCorner", "StreakSlots"]:
		var c := hud.get_node_or_null(path) as CanvasItem
		if c and c.visible:
			c.visible = false
			_hidden.append(c)
	if hud.overlay and hud.overlay.visible:
		hud.overlay.visible = false
		_hidden.append(hud.overlay)
	_banner = _label(hud, "SpectateBanner", 22, Control.PRESET_CENTER_TOP, 58.0)
	_hint = _label(hud, "SpectateHint", 15, Control.PRESET_CENTER_BOTTOM, -44.0)


func _label(hud: Control, n: String, font_size: int, preset: int, y: float) -> Label:
	var l := Label.new()
	l.name = n
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # tekst komt al vertaald uit _refresh_text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	hud.add_child(l)
	l.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.offset_top += y
	l.offset_bottom += y
	return l


## Wie je kunt volgen: elke pawn, op peer-id, zodat doorstappen vast blijft.
static func candidates() -> Array[Player]:
	var out: Array[Player] = []
	for p in Game.players():
		if p != null and is_instance_valid(p) and not p.is_queued_for_deletion():
			out.append(p)
	out.sort_custom(func(a: Player, b: Player) -> bool: return a.peer_id < b.peer_id)
	return out


## Volgende (`dir` 1), vorige (-1) of eerste levende (0) speler; levende spelers gaan voor.
func _pick(dir: int) -> void:
	var list := candidates()
	if list.is_empty():
		_set_target(null)
		return
	var alive := list.filter(func(p: Player) -> bool: return not p.is_dead)
	var pool: Array = alive if not alive.is_empty() else list
	var i := pool.find(target)
	if dir == 0 or i < 0:
		_set_target(pool[0] if i < 0 else target) # 0: een geldige speler blijft staan
		return
	_set_target(pool[posmod(i + dir, pool.size())])


func _set_target(p: Player) -> void:
	if p == target:
		return
	target = p
	_dead_t = 0.0
	_snap = true
	var hud := _hud()
	if hud and hud.combo_meter:
		hud.combo_meter.reset()
	var mm := hud.get_node_or_null("Minimap") as Minimap if hud else null
	if mm:
		mm.player = p
	if Game.is_networked() and not multiplayer.is_server():
		request_follow.rpc_id(1, p.peer_id if p else 0)


func next_view() -> void:
	view = ((view + 1) % View.size()) as View
	_snap = true
	if view == View.FREE:
		var e := cam.global_transform.basis.get_euler(EULER_ORDER_YXZ)
		_pitch = e.x
		_yaw = e.y


func _unhandled_input(event: InputEvent) -> void:
	if not active or Game.chat_open or Game.pause_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and view == View.FREE:
		var rel := (event as InputEventMouseMotion).relative * Player.MOUSE_SENS * Game.mouse_sens
		_look(-rel.x, -rel.y * (-1.0 if Game.invert_y else 1.0))
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("fire"):
		_pick(1)
	elif event.is_action_pressed("zoom"):
		_pick(-1)
	elif event.is_action_pressed("reload"):
		next_view()
	else:
		return
	get_viewport().set_input_as_handled()


## Draait de vrije camera: `yaw` en `pitch` erbij, in radialen.
func _look(yaw: float, pitch: float) -> void:
	_yaw += yaw
	_pitch = clampf(_pitch + pitch, -Player.MAX_PITCH, Player.MAX_PITCH)


func _process(delta: float) -> void:
	if not active:
		return
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		target = null
		_pick(0)
	elif target.is_dead and Game.is_defuse():
		_dead_t += delta
		if _dead_t >= DEAD_SWITCH:
			_pick(1)
	else:
		_dead_t = 0.0
	match view:
		View.FREE:
			_fly(delta)
		View.FIRST:
			if target:
				cam.global_transform = first_person_xform(target)
		View.THIRD:
			if target:
				var spot := DefuseSpectate.shoulder_spot(get_world_3d().direct_space_state, target)
				cam.global_position = spot[0] if _snap else cam.global_position.lerp(spot[0], clampf(DefuseSpectate.FOLLOW * delta, 0.0, 1.0))
				_snap = false
				if not (spot[1] as Vector3).is_equal_approx(cam.global_position):
					cam.look_at(spot[1], Vector3.UP)
	# De final killcam neemt de camera; daarna nemen we hem terug.
	if not Game.killcam_active and not cam.current:
		cam.current = true
	_refresh_text()


## 1e persoon: het oog van de speler, met zijn kijkrichting, net voor het gezicht.
static func first_person_xform(p: Player) -> Transform3D:
	var pitch := p.head.rotation.x if p.head else 0.0
	var basis := Basis(Vector3.UP, p.rotation.y) * Basis(Vector3.RIGHT, pitch)
	var eye := p.head.global_position if p.head and p.head.is_inside_tree() else p.global_position + Vector3(0, 1.55, 0)
	return Transform3D(basis, eye + basis * Vector3.FORWARD * FIRST_AHEAD)


func _fly(delta: float) -> void:
	if Game.chat_open or Game.pause_open:
		return
	var d := PadInput.look_step(Input.get_vector("look_left", "look_right", "look_up", "look_down", PadInput.LOOK_DEADZONE), delta, Game.pad_sens)
	if d != Vector2.ZERO:
		_look(d.x, -d.y if Game.invert_y else d.y)
	var basis := Basis.from_euler(Vector3(_pitch, _yaw, 0.0), EULER_ORDER_YXZ)
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := basis * Vector3(move.x, 0.0, move.y)
	dir.y += Input.get_action_strength("jump") - Input.get_action_strength("crouch")
	var speed := FREE_SPEED * (FREE_FAST if Input.is_action_pressed("sprint") else 1.0)
	cam.global_transform = Transform3D(basis, cam.global_position + dir.limit_length(1.0) * speed * delta)


func _refresh_text() -> void:
	if _banner == null:
		return
	var who: String = target.display_name if target and view != View.FREE else ""
	var mode := tr(VIEW_NAMES[view])
	_banner.text = (tr("WATCHING %s") % who + "  ·  " + mode) if who != "" else mode
	_hint.text = tr("Fire: next player  ·  Aim: previous  ·  Reload: camera") if view != View.FREE \
		else tr("Move to fly  ·  Jump up  ·  Crouch down  ·  Sprint faster  ·  Reload: camera")
