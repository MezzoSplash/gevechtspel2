extends Node3D
## Eén Trials-run (#325): checkpoints, klok, beste tijd en de ghost. Solo, dus geen autoriteit of
## replicatie: de runner hangt aan de map en de lokale pawn.
##
## Regels (zoals een match): dezelfde pawn, dezelfde physics, geen cheats. Vallen in het water zet je
## terug op je laatste checkpoint en de klok loopt door; je kunt een checkpoint niet overslaan, want
## alleen de volgende telt.
signal finished(ms: int, is_best: bool)
signal line_switched(index: int)
signal run_started
## #426: "volgende lijn" voorbij de laatste lijn van deze map vraagt om de volgende map. Main laadt die;
## de runner zelf kan geen map wisselen.
signal map_requested(map: StringName)

const MAP_DETAIL_BEAM := Vector3(0.9, 6.0, 0.9)
const MARK_R := 1.5
const START_Y := 8.0 # waar de vloerprobe begint

var map_id: StringName = &"townhouses"
var line_index := 0
var lines: Array = []
var checkpoints: Array[Vector3] = []
var player: Player
var map_node: Node3D

var running := false # klok loopt
var finished_run := false
var next_cp := 1
var run_ms := 0
var best := 0
var falls := 0
var fall_y := Trials.FALL_Y
var splits := PackedInt32Array() # ms bij elk checkpoint van deze run
var best_splits := PackedInt32Array() # ... en van de beste run
var split_delta := 0 # laatste tussentijd min die van de beste run
var split_shown := 0.0 # s dat die nog in beeld staat (0: niets)
const SPLIT_SHOW := 3.0
var _run_s := 0.0 # de klok in seconden; run_ms volgt hieruit (geen afronding per tick)

var _start_point := Vector3.ZERO
var _last_safe := Vector3.ZERO
var _recording := PackedFloat32Array()
var _rec_accum := 0.0
var _sample_hz := 30.0 # 30 Hz is genoeg voor een ghost en houdt de opname klein

var _markers: Array[MeshInstance3D] = []
var _ghost: MeshInstance3D
var _ghost_data := PackedFloat32Array()
var _ghost_t := 0.0
## #426: de ghost van de wereld-#1 van deze lijn (goud), van de master via TrialsOnline ("Online").
var _world_ghost: MeshInstance3D
var _world_data := PackedFloat32Array()
var online: Node
var _verbose := true
## Main zet dit aan voor Trials: dan loopt "volgende lijn" door naar de volgende map. De tutorial en de
## checks laten het uit en blijven op hun eigen lijnen.
var multi_map := false
## #426: de datum van de dagelijkse uitdaging als deze run die lijn is ("" als het een gewone run is).
## Wissel je met "volgende lijn" naar een andere lijn, dan is het geen dagrun meer (is_daily).
var daily := ""
var daily_best := 0
var daily_record := false # de laatste finish was de beste van vandaag


func setup(node: Node3D, pawn: Player, map: StringName, line := 0) -> bool:
	map_node = node
	player = pawn
	map_id = map
	lines = Trials.load_lines(map_id)
	if lines.is_empty():
		push_warning("Trials: geen lijnen voor %s" % map_id)
		return false
	line_index = clampi(line, 0, lines.size() - 1)
	return _load_line()


func current_line() -> Dictionary:
	if line_index < 0 or line_index >= lines.size():
		return {}
	return lines[line_index]


func _load_line() -> bool:
	if lines.is_empty():
		return false
	var line := current_line()
	var raw: Array = line["checkpoints"]
	checkpoints.clear()
	for p in raw:
		checkpoints.append(_floor_at(p))
	if checkpoints.size() < 2:
		push_warning("Trials: lijn %s heeft te weinig bruikbare checkpoints" % String(line.get("id", "?")))
		return false
	best = Trials.best_ms(map_id, line_index)
	best_splits = Trials.best_splits(map_id, line_index)
	fall_y = float(line.get("fall_y", Trials.FALL_Y))
	_ghost_data = Trials.load_ghost(map_id, line_index)
	_world_data = PackedFloat32Array() # TrialsOnline haalt die van de nieuwe lijn
	_build_markers()
	_place_player()
	_reset_run()
	if _verbose:
		print("Trials: %s / %s, %d checkpoints, beste %s" % [map_id, line["name"], checkpoints.size(), Trials.format_ms(best)])
	return true


## Zoekt de vloer onder een punt. Zonder vloer blijft de hint-Y staan, zodat de check kan melden dat er
## iets niet klopt in plaats van stil te verdwijnen.
func _floor_at(p: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from := Vector3(p.x, p.y + START_Y, p.z)
	var to := Vector3(p.x, p.y - 4.0, p.z)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return p
	return Vector3(p.x, float((hit["position"] as Vector3).y) + 0.05, p.z)


func _place_player() -> void:
	if player == null:
		return
	player.global_position = checkpoints[0]
	player.velocity = Vector3.ZERO
	_face(checkpoints[1] if checkpoints.size() > 1 else checkpoints[0])
	_start_point = checkpoints[0]
	_last_safe = checkpoints[0]


## Kijk naar `at` (alleen draaien, horizontaal): na een start, restart of val sta je richting het
## volgende checkpoint in plaats van tegen een muur (playtest).
func _face(at: Vector3) -> void:
	var d := at - player.global_position
	d.y = 0.0
	if d.length() < 0.01:
		return
	var yaw := atan2(-d.x, -d.z)
	player.rotation.y = yaw
	player._yaw = yaw
	player._pitch = 0.0
	if player.head:
		player.head.rotation.x = 0.0


func _reset_run() -> void:
	running = false
	finished_run = false
	next_cp = 1
	run_ms = 0
	_run_s = 0.0
	splits = PackedInt32Array()
	split_delta = 0
	split_shown = 0.0
	falls = 0
	_recording = PackedFloat32Array()
	_rec_accum = 0.0
	_ghost_t = 0.0
	if _ghost != null:
		_ghost.global_position = checkpoints[0] if not checkpoints.is_empty() else Vector3.ZERO
		_ghost.visible = not _ghost_data.is_empty()
	if _world_ghost != null:
		_world_ghost.global_position = checkpoints[0] if not checkpoints.is_empty() else Vector3.ZERO
	_update_markers()


func restart() -> void:
	_place_player()
	_reset_run()


func next_line() -> void:
	if lines.is_empty():
		return
	if multi_map and line_index == lines.size() - 1 and Trials.next_map(map_id) != map_id:
		map_requested.emit(Trials.next_map(map_id))
		return
	line_index = (line_index + 1) % lines.size()
	_clear_markers()
	_load_line()
	line_switched.emit(line_index)


## Rebindable (Settings > Controls): trials_restart (R) and trials_next_line (N). T used to be
## hard-coded here and is the chat key, so opening chat also skipped the line (playtest).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("trials_restart"):
		restart()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("trials_next_line"):
		next_line()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	if player.is_dead:
		return
	if not finished_run:
		if not running:
			# De klok start pas als je echt van de start wegloopt; anders telt de spawn mee.
			if _flat_distance(player.global_position, checkpoints[0]) > Trials.START_M:
				running = true
				run_started.emit()
		if running:
			_run_s += delta
			run_ms = int(roundi(_run_s * 1000.0))
			_record(delta)
			_check_fall()
			_check_checkpoints()
	split_shown = maxf(split_shown - delta, 0.0)
	_update_ghost(delta)
	_update_markers()


func _record(delta: float) -> void:
	# 30 Hz: niet elke tick, zodat een lange run geen megabytes wordt.
	_rec_accum += delta
	if _rec_accum < 1.0 / _sample_hz:
		return
	_rec_accum = 0.0
	_recording.append(player.global_position.x)
	_recording.append(player.global_position.y)
	_recording.append(player.global_position.z)
	_recording.append(player.rotation.y)


func _check_fall() -> void:
	if player.global_position.y > fall_y:
		_last_safe = player.global_position
		return
	# In het water: terug naar het laatste checkpoint. De klok loopt door en de run blijft geldig; dit is
	# een oefenbaan, geen straf.
	falls += 1
	var back := checkpoints[maxi(0, next_cp - 1)]
	player.global_position = back + Vector3.UP * 1.2
	player.velocity = Vector3.ZERO
	_face(checkpoints[mini(next_cp, checkpoints.size() - 1)])
	_last_safe = back


func _check_checkpoints() -> void:
	if next_cp >= checkpoints.size():
		return
	if not at_checkpoint(next_cp):
		return
	_note_split()
	if next_cp == checkpoints.size() - 1:
		_finish()
		return
	next_cp += 1
	_last_safe = checkpoints[next_cp - 1]


## Binnen de straal én in de hoogte bij checkpoint `i`. Alleen vlak meten liet een checkpoint op een
## dak tellen als je eronder door liep.
func at_checkpoint(i: int) -> bool:
	var cp := checkpoints[i]
	return _flat_distance(player.global_position, cp) <= Trials.PICK_M \
		and absf(player.global_position.y - cp.y) <= Trials.PICK_DY


## Tussentijd bij het checkpoint dat net gehaald is, en het verschil met de beste run op dat punt.
func _note_split() -> void:
	splits.append(run_ms)
	var k := splits.size() - 1
	if k < best_splits.size():
		split_delta = run_ms - best_splits[k]
		split_shown = SPLIT_SHOW


func _finish() -> void:
	running = false
	finished_run = true
	next_cp = checkpoints.size()
	var is_best := Trials.save_best(map_id, line_index, run_ms, _recording, splits)
	if is_best:
		best = run_ms
		best_splits = splits.duplicate()
		_ghost_data = _recording.duplicate()
	daily_record = false
	if is_daily():
		daily_record = Trials.save_daily(daily, run_ms)
		if daily_record:
			daily_best = run_ms
	finished.emit(run_ms, is_best)
	_update_markers()


## #426: de opname van de laatste run (voor de online lijst; geldig tot de volgende start).
func last_recording() -> PackedFloat32Array:
	return _recording


## #426: de ghost van de wereld-#1, of leeg om hem weg te halen.
func set_world_ghost(data: PackedFloat32Array) -> void:
	_world_data = data


func is_daily() -> bool:
	if daily == "":
		return false
	var pick := Trials.daily_pick(daily)
	return StringName(pick.get("map", &"")) == map_id and int(pick.get("line", -1)) == line_index


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- markers en ghost -------------------------------------------------------


func _build_markers() -> void:
	_clear_markers()
	for i in checkpoints.size():
		var m := MeshInstance3D.new()
		var mesh := TorusMesh.new()
		mesh.inner_radius = MARK_R * 0.72
		mesh.outer_radius = MARK_R
		m.mesh = mesh
		m.position = checkpoints[i] + Vector3.UP * 0.08
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.4, 0.9, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.4, 0.9, 1.0)
		mat.emission_energy_multiplier = 0.8
		m.material_override = mat
		m.set_meta("index", i)
		add_child(m)
		_markers.append(m)
		var beam := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = MAP_DETAIL_BEAM
		beam.mesh = box
		beam.position = checkpoints[i] + Vector3.UP * MAP_DETAIL_BEAM.y * 0.5
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.35, 0.8, 1.0, 0.12)
		bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bmat.emission_enabled = true
		bmat.emission = Color(0.35, 0.8, 1.0)
		bmat.emission_energy_multiplier = 0.35
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam.material_override = bmat
		beam.set_meta("index", i)
		beam.set_meta("beam", true)
		add_child(beam)
		_markers.append(beam)
	_build_ghost()
	_update_markers()


func _build_ghost() -> void:
	for g in [_ghost, _world_ghost]:
		if g != null and is_instance_valid(g):
			g.queue_free()
	# De ghost is alleen het lichaam: geen wapen, geen animatie (besluit Gianni op #325).
	_ghost = _ghost_mesh(Color(0.55, 0.85, 1.0, 0.35))
	_ghost.visible = not _ghost_data.is_empty()
	_world_ghost = _ghost_mesh(Color(1.0, 0.8, 0.3, 0.35))
	_world_ghost.name = "WorldGhost"
	_world_ghost.visible = false


func _ghost_mesh(col: Color) -> MeshInstance3D:
	var g := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.42
	capsule.height = 1.8
	g.mesh = capsule
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	g.material_override = mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)
	return g


func _update_ghost(delta: float) -> void:
	if running:
		_ghost_t += delta
	_pose_ghost(_ghost, _ghost_data)
	_pose_ghost(_world_ghost, _world_data)


## Zet een ghost op zijn plek op _ghost_t. Tijdens de run loopt hij rond (met een korte pauze aan het
## eind); na de finish blijft hij staan waar hij was, of aan zijn eigen finish.
func _pose_ghost(g: MeshInstance3D, data: PackedFloat32Array) -> void:
	if g == null or not is_instance_valid(g):
		return
	if data.size() < 8:
		g.visible = false
		return
	g.visible = true
	var samples := data.size() / 4
	var dur := float(samples - 1) / _sample_hz
	if dur <= 0.0:
		return
	var t := minf(_ghost_t, dur) if finished_run else minf(fposmod(_ghost_t, dur + 0.75), dur)
	var f := t * _sample_hz
	var i := clampi(int(floor(f)), 0, samples - 2)
	var frac := clampf(f - float(i), 0.0, 1.0)
	var a := Vector3(data[i * 4], data[i * 4 + 1], data[i * 4 + 2])
	var b := Vector3(data[(i + 1) * 4], data[(i + 1) * 4 + 1], data[(i + 1) * 4 + 2])
	g.global_position = a.lerp(b, frac)
	g.rotation.y = lerp_angle(data[i * 4 + 3], data[(i + 1) * 4 + 3], frac)


func _update_markers() -> void:
	for m in _markers:
		if not is_instance_valid(m):
			continue
		var i := int(m.get_meta("index", -1))
		var is_beam := bool(m.get_meta("beam", false))
		var mat := m.material_override as StandardMaterial3D
		if mat == null:
			continue
		var col: Color
		if finished_run:
			col = Color(0.4, 1.0, 0.6)
		elif i < next_cp:
			col = Color(0.35, 0.5, 0.55) # gehad: gedempt
		elif i == next_cp:
			col = Color(1.0, 0.86, 0.35) # volgende
		else:
			col = Color(0.4, 0.9, 1.0)
		mat.albedo_color = Color(col.r, col.g, col.b, 0.12 if is_beam else 1.0)
		mat.emission = col
		mat.emission_energy_multiplier = 1.2 if i == next_cp and not is_beam else (0.35 if is_beam else 0.7)


func _clear_markers() -> void:
	for m in _markers:
		if is_instance_valid(m):
			m.queue_free()
	_markers.clear()


func progress_text() -> String:
	if checkpoints.is_empty():
		return "0/0"
	return "%d/%d" % [mini(next_cp, checkpoints.size() - 1), checkpoints.size() - 1]


## Het verschil met de beste run bij het laatst gehaalde checkpoint, een paar seconden lang. Het oude
## getal vergeleek de lopende klok met de eindtijd van de beste run, en dat zegt onderweg niets.
func delta_vs_best() -> String:
	if split_shown <= 0.0:
		return ""
	if absi(split_delta) < 5:
		return "±0.00s"
	return "%s%s" % ["-" if split_delta < 0 else "+", Trials.format_ms(absi(split_delta))]


## Sneller dan de beste run bij het laatste checkpoint? Voor de kleur in de HUD.
func ahead_of_best() -> bool:
	return split_delta < 0
