extends Node3D
## #325: de style-trial. 30 s zoveel mogelijk style op een map: combo's opbouwen met beweging (Combo) en
## ze landen op doelen die stilstaan. Een doel is een gewone pawn zonder brein, dus met dezelfde hitboxen,
## trucs en punten als in een match (Style, ComboLedger); geraakt komt hij na de gewone respawn op een
## andere plek terug. De plekken zijn de checkpoints van de Trials-lijnen van de map (Trials.style_spots).
##
## Solo en lokaal. De klok start als je van de start wegloopt. Alleen terwijl hij loopt staat
## Game._round_active aan, dus vóór de start en na de tijd bouwt er geen combo op; een combo die bij nul
## nog open staat, is niet geland en telt niet (zoals een combo die afloopt). Vallen zet je terug op de
## start, de klok loopt door en de combo is weg (zoals doodgaan).
signal finished(points: int, is_best: bool)
signal run_started

const START_Y := 8.0 # waar de vloerprobe begint, zoals in TrialsRun
## #553: opnieuw beginnen is een eigen actie (style_restart: Backspace, pad D-pad ↓) die je even vasthoudt.
## R is herladen en daarmee schiet je hier op doelen, en Back is het scorebord (dat hield je na een run
## vast en dat begon hem opnieuw: trials_restart zat ook op Back). Een losse tik gooit nooit een run weg.
const RESTART_HOLD := 0.6

var map_id: StringName = &"townhouses"
var player: Player
var main: Node
var targets: Array[Player] = []
var spots: Array[Vector3] = []

var running := false
var finished_run := false
var time_left := Trials.STYLE_TIME
var points := 0
var best := 0
var record := false # de laatste run was een nieuw record
var fall_y := Trials.FALL_Y
var falls := 0
var restart_hold := 0.0 # hoe lang style_restart nu vastgehouden is (de HUD toont de voortgang)

var _base := 0 # de style van de speler toen de klok startte
var _start := Vector3.ZERO
var _next_spot := 0
var _dead := {} # doel-peer -> was dood bij de vorige tick
var _hold_spent := false # deze druk heeft al herstart; eerst loslaten


## `m` is Main: de doelen komen via MainSpawn in players_root, zodat de sessie ze opruimt.
func setup(m: Node, pawn: Player, map: StringName) -> bool:
	main = m
	player = pawn
	map_id = map
	var lines := Trials.load_lines(map)
	if lines.is_empty():
		return false
	fall_y = float((lines[0] as Dictionary).get("fall_y", Trials.FALL_Y))
	_start = _floor_at(Trials.style_start(map))
	spots.clear()
	for p in Trials.style_spots(map):
		spots.append(_floor_at(p))
	if spots.size() < Trials.STYLE_TARGETS:
		return false
	best = Trials.style_best(map)
	_place_player()
	for i in Trials.STYLE_TARGETS:
		_spawn_target(i)
	_reset_run()
	return true


func _floor_at(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + START_Y, p.z), Vector3(p.x, p.y - 4.0, p.z))
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return p
	return Vector3(p.x, float((hit["position"] as Vector3).y) + 0.05, p.z)


func _place_player() -> void:
	if player == null:
		return
	var yaw := _yaw_to(_start, spots[0] if not spots.is_empty() else _start + Vector3.FORWARD)
	player.global_position = _start
	player.velocity = Vector3.ZERO
	player.rotation.y = yaw
	player._yaw = yaw
	player._pitch = 0.0
	if player.head:
		player.head.rotation.x = 0.0
	player._spawn_xform = Transform3D(Basis(Vector3.UP, yaw), _start) # een dood (eigen granaat) begint hier


static func _yaw_to(from: Vector3, at: Vector3) -> float:
	var d := at - from
	return atan2(-d.x, -d.z) if Vector2(d.x, d.z).length() > 0.01 else 0.0


func _spawn_target(i: int) -> void:
	var id: int = main._bot_id_counter
	main._bot_id_counter -= 1
	var pos := _take_spot()
	MainSpawn.add_pawn(main, {
		"id": id, "pos": pos, "yaw": _yaw_to(pos, _start), "n": "Target %d" % (i + 1),
		"bot": true, "team": Game.TEAM_B, "loadout": 0,
	})
	var t := Game.player_for_peer(id)
	if t == null:
		push_warning("Style-trial: doel %d kwam niet binnen" % id)
		return
	t._bot_brain = null # een doel staat stil en schiet niet terug
	t._spawn_protect = 0.0 # doelen schieten niet terug, dus geen spawn-bescherming
	t._spawn_xform = Transform3D(Basis(Vector3.UP, _yaw_to(pos, _start)), pos)
	targets.append(t)
	_dead[id] = false


## De volgende plek in de rij die vrij is: niet bij de speler en niet bij een levend doel. Zijn alle
## plekken bezet (een kleine map), dan gewoon de volgende.
func _take_spot() -> Vector3:
	var n := spots.size()
	var me := player.global_position if player != null else _start
	for k in n:
		var p := spots[(_next_spot + k) % n]
		if p.distance_to(me) < Trials.STYLE_TARGET_GAP or _spot_taken(p):
			continue
		_next_spot = (_next_spot + k + 1) % n
		return p
	var p := spots[_next_spot % n]
	_next_spot = (_next_spot + 1) % n
	return p


func _spot_taken(p: Vector3) -> bool:
	for t in targets:
		if is_instance_valid(t) and not t.is_dead and t.global_position.distance_to(p) < Trials.STYLE_SPOT_MERGE:
			return true
	return false


func _reset_run() -> void:
	running = false
	finished_run = false
	time_left = Trials.STYLE_TIME
	points = 0
	falls = 0
	record = false
	_set_live(false)


func restart() -> void:
	_bail()
	_place_player()
	_next_spot = 0
	for t in targets:
		if is_instance_valid(t) and not t.is_dead:
			var pos := _take_spot()
			t.global_position = pos
			t.rotation.y = _yaw_to(pos, _start)
	_reset_run()


## Vasthouden, niet tikken: pas na RESTART_HOLD begint de run opnieuw, en daarna pas weer na loslaten.
## Niet terwijl de chat open is (Backspace is dan gewoon wissen); de pauze zet de boom zelf stil.
func _tick_restart(delta: float) -> void:
	var held := Input.is_action_pressed("style_restart") and not Game.chat_open
	if not held:
		restart_hold = 0.0
		_hold_spent = false
		return
	if _hold_spent:
		return
	restart_hold += delta
	if restart_hold >= RESTART_HOLD:
		restart_hold = 0.0
		_hold_spent = true
		restart()


## Wat de eindstand betekent, voor het eindscherm: &"record" (opgeslagen), &"below_best" (geen record,
## alleen het beste wordt bewaard) of &"no_score" (geen combo geland, er valt niets op te slaan).
func result_status() -> StringName:
	if points <= 0:
		return &"no_score"
	return &"record" if record else &"below_best"


func _physics_process(delta: float) -> void:
	_tick_restart(delta)
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	_tick_targets()
	if finished_run:
		return
	if not running:
		if player.is_dead or Vector2(player.global_position.x - _start.x, player.global_position.z - _start.z).length() <= Trials.START_M:
			return
		_begin()
	time_left = maxf(time_left - delta, 0.0)
	points = _style() - _base
	if not player.is_dead:
		_check_fall()
	if time_left <= 0.0:
		_finish()


func _begin() -> void:
	running = true
	_base = _style()
	_set_live(true)
	run_started.emit()


func _finish() -> void:
	_bail() # niet geland is niet gescoord
	running = false
	finished_run = true
	_set_live(false)
	points = _style() - _base
	record = Trials.save_style(map_id, points)
	if record:
		best = points
	finished.emit(points, record)


## Een geraakt doel krijgt bij zijn dood een nieuwe plek; de gewone respawn (Game.respawn_pawn, TDM:
## `_spawn_xform`) zet hem daar neer.
func _tick_targets() -> void:
	for t in targets:
		if not is_instance_valid(t):
			continue
		var was: bool = _dead.get(t.peer_id, false)
		if t.is_dead and not was:
			var pos := _take_spot()
			t._spawn_xform = Transform3D(Basis(Vector3.UP, _yaw_to(pos, player.global_position)), pos)
		elif was and not t.is_dead:
			t._spawn_protect = 0.0 # net gerespawnd: meteen raakbaar
		_dead[t.peer_id] = t.is_dead


func _check_fall() -> void:
	if player.global_position.y > fall_y:
		return
	falls += 1
	_bail()
	player.global_position = _start + Vector3.UP * 1.2
	player.velocity = Vector3.ZERO


func _style() -> int:
	var row: Dictionary = Game.scores.get(player.peer_id, {})
	return int(row.get("style", 0))


func _bail() -> void:
	if player != null and is_instance_valid(player):
		Game._combo_end(player.peer_id, "bailed", 0)


## Combo's bouwen alleen op terwijl de klok loopt (ComboLedger.move kijkt naar _round_active).
func _set_live(on: bool) -> void:
	Game._round_active = on


func _exit_tree() -> void:
	_set_live(false)


func live_targets() -> int:
	var n := 0
	for t in targets:
		if is_instance_valid(t) and not t.is_dead:
			n += 1
	return n
