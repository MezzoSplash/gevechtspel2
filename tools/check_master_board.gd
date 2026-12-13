extends Node
## #426: de online ranglijsten op de master, zonder sockets (die doet net_master.sh).
##
## Wat het bewijst:
## 1. GhostCheck laat een gewone run door (ook met een val die je terugzet) en weigert: te snel, een
##    checkpoint overslaan, vooruit teleporteren, een tijd die niet bij de ghost past, foute tussentijden,
##    NaN, een start die niet bij de start ligt;
## 2. een echte opname van trials_run.gd (de pawn loopt de lijn, met een val) komt door GhostCheck;
## 3. MasterBoard: beste tijd per speler, de plek, de top met namen, je eigen plek, de ghost van #1,
##    alleen de top 10 houdt een ghost, alles staat na een herstart nog op schijf, het token zelf niet;
## 4. de daglijst: alleen de lijn van vandaag, oude dagen gaan weg;
## 5. de master beantwoordt submit/board/ghost via MasterServer.handle.
const FAIL_LIMIT := 40
const DIR := "user://master_check"

var failures := 0
var checks := 0
var failures_shown := 0


func _ready() -> void:
	await get_tree().physics_frame
	_rmrf(DIR)
	_test_check()
	await _test_real_run()
	_test_board()
	_test_daily()
	_test_server()
	_rmrf(DIR)
	print("MASTER BOARD CHECK: %s (%d failures, %d checks)" % ["OK" if failures == 0 else "FAIL", failures, checks])
	get_tree().quit(0 if failures == 0 else 1)


func _ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  PASS ", what)
		return
	failures += 1
	if failures_shown < FAIL_LIMIT:
		failures_shown += 1
		print("  FAIL ", what)


func _cps(map: StringName, line: int) -> Array:
	return Trials.load_lines(map)[line].checkpoints


## Een run zoals trials_run.gd hem opneemt: 60 ticks per seconde, een sample op elke tweede tick, een
## checkpoint telt binnen PICK_M. `way` is een rij punten; een {"to": Vector3} is een sprong in één tick.
func _synth(cps: Array, speed: float, way: Array = []) -> Dictionary:
	if way.is_empty():
		way = cps.duplicate()
	var pos: Vector3 = way[0]
	var wi := 1
	var tick := 0
	var rec := PackedFloat32Array()
	var splits := PackedInt32Array()
	var next := 1
	var step := speed / 60.0
	while next < cps.size() and tick < 60 * 300:
		tick += 1
		var left := step
		while left > 0.0 and wi < way.size():
			if way[wi] is Dictionary:
				pos = way[wi].to
				wi += 1
				break
			var d: Vector3 = (way[wi] as Vector3) - pos
			if d.length() <= left:
				pos = way[wi]
				left -= d.length()
				wi += 1
			else:
				pos += d.normalized() * left
				left = 0.0
		if tick % 2 == 0:
			rec.append_array([pos.x, pos.y, pos.z, 0.0])
		var cp: Vector3 = cps[next]
		if Vector2(pos.x - cp.x, pos.z - cp.z).length() <= Trials.PICK_M and absf(pos.y - cp.y) <= Trials.PICK_DY:
			splits.append(roundi(float(tick) * 1000.0 / 60.0))
			next += 1
	return {"ms": splits[splits.size() - 1] if not splits.is_empty() else 0, "splits": splits, "g": rec}


func _check(cps: Array, r: Dictionary) -> String:
	return GhostCheck.validate(cps, int(r.ms), r.splits, r.g)


func _test_check() -> void:
	var cps := _cps(&"townhouses", 0)
	var good := _synth(cps, 10.0)
	_ok((good.splits as PackedInt32Array).size() == cps.size() - 1, "the synthetic run reaches every checkpoint")
	_ok(_check(cps, good) == "", "a normal run at 10 m/s is accepted (%s)" % _check(cps, good))
	var quick := _synth(cps, 24.0)
	_ok(_check(cps, quick) == "", "a run at 24 m/s (surf speed) is accepted (%s)" % _check(cps, quick))
	var fast := _synth(cps, 45.0)
	_ok(_check(cps, fast).begins_with("moved too fast"), "a run at 45 m/s is refused (%s)" % _check(cps, fast))
	# Een val na checkpoint 2: terug naar checkpoint 2, dan verder.
	var c1: Vector3 = cps[1]
	var c2: Vector3 = cps[2]
	var c3: Vector3 = cps[3]
	var way: Array = [cps[0], c1, c2, c2.lerp(c3, 0.5), c2.lerp(c3, 0.5) + Vector3(0, -6, 0), {"to": c2 + Vector3.UP * 1.2}]
	way.append_array(cps.slice(3))
	var fall := _synth(cps, 10.0, way)
	_ok(_check(cps, fall) == "", "a fall that puts you back on the last checkpoint is accepted (%s)" % _check(cps, fall))
	# Vooruit springen naar een checkpoint dat je nog niet had.
	var c5: Vector3 = cps[5]
	way = [cps[0], c1, c2.lerp(c1, 0.4), {"to": c5 + Vector3(1.5, 0, 0)}, c2, c3]
	way.append_array(cps.slice(4))
	var warp := _synth(cps, 10.0, way)
	_ok(_check(cps, warp) != "", "a jump ahead to a checkpoint you did not have is refused (%s)" % _check(cps, warp))
	# Om een checkpoint heen (6 m ernaast), met tussentijden alsof hij gehaald is.
	var bent := cps.duplicate()
	bent[4] = (cps[4] as Vector3) + Vector3(6, 0, 0)
	var skip := _synth(bent, 10.0)
	_ok(_check(cps, skip) == "checkpoint 4 not reached at its split", "going around a checkpoint is refused (%s)" % _check(cps, skip))
	var half := {"ms": int(good.ms) / 2, "splits": good.splits, "g": good.g}
	_ok(GhostCheck.validate(cps, int(half.ms), _scaled(good.splits, 0.5), good.g) == "ghost does not match the time", "a time that does not fit the ghost is refused")
	var bad_splits: PackedInt32Array = (good.splits as PackedInt32Array).duplicate()
	bad_splits.remove_at(1)
	_ok(GhostCheck.validate(cps, int(good.ms), bad_splits, good.g) == "wrong number of splits", "a missing split is refused")
	var swapped: PackedInt32Array = (good.splits as PackedInt32Array).duplicate()
	var s0 := swapped[0]
	swapped[0] = swapped[1]
	swapped[1] = s0
	_ok(GhostCheck.validate(cps, int(good.ms), swapped, good.g) == "splits out of order", "splits out of order are refused")
	var late: PackedInt32Array = (good.splits as PackedInt32Array).duplicate()
	late[0] = late[1] - 5 # checkpoint 1 pas waar checkpoint 2 al is (14 m verder)
	_ok(GhostCheck.validate(cps, int(good.ms), late, good.g).contains("checkpoint 1"), "a split that does not match the ghost is refused")
	var nan: PackedFloat32Array = (good.g as PackedFloat32Array).duplicate()
	nan[41] = NAN
	_ok(GhostCheck.validate(cps, int(good.ms), good.splits, nan) == "ghost out of bounds", "a NaN in the ghost is refused")
	var moved: PackedFloat32Array = (good.g as PackedFloat32Array).duplicate()
	for k in moved.size() / 4:
		moved[k * 4] += 40.0
	_ok(GhostCheck.validate(cps, int(good.ms), good.splits, moved) == "ghost does not start at the start", "a ghost away from the start is refused")
	_ok(GhostCheck.validate(cps, 500, PackedInt32Array([500]), good.g) == "time out of range", "half a second is out of range")
	_ok(GhostCheck.validate([], int(good.ms), good.splits, good.g) == "no such line", "no checkpoints is no line")


func _scaled(a: PackedInt32Array, f: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for v in a:
		out.append(int(float(v) * f))
	return out


## De echte runner neemt op terwijl de pawn de lijn loopt (zonder physics: de check zet de positie elke
## tick), met een val in het water halverwege. Wat hij opneemt moet door GhostCheck komen.
func _test_real_run() -> void:
	Trials.clear_all()
	var scene := (load("res://scenes/maps/townhouses.tscn") as PackedScene).instantiate() as Node3D
	add_child(scene)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = 1
	p.set_physics_process(false)
	add_child(p)
	await get_tree().physics_frame
	var run := Node3D.new()
	run.set_script(load("res://scripts/trials_run.gd"))
	add_child(run)
	_ok(run.setup(scene, p, &"townhouses", 0), "the runner loads townhouses line 0")
	var got := {"ms": 0}
	run.finished.connect(func(ms: int, _b: bool) -> void:
		got.ms = ms
		got.g = run.last_recording().duplicate()
		got.splits = (run.splits as PackedInt32Array).duplicate())
	var cps: Array = run.checkpoints
	var fell := false
	var at: Vector3 = cps[0]
	for i in range(1, cps.size()):
		var target: Vector3 = cps[i]
		while at.distance_to(target) > 0.01 and not run.finished_run:
			at = at.move_toward(target, 11.0 / 60.0)
			if i == 3 and not fell and at.distance_to(target) < (target - (cps[2] as Vector3)).length() * 0.5:
				# Van de kade het water in: zakken tot de runner je terugzet.
				fell = true
				while int(run.falls) == 0:
					at.y -= 9.0 / 60.0
					p.global_position = at
					await get_tree().physics_frame
				at = p.global_position
				continue
			p.global_position = at
			await get_tree().physics_frame
	for j in 3:
		await get_tree().physics_frame
	_ok(run.finished_run and int(got.ms) > 0, "the walked run finishes (%d ms)" % int(got.ms))
	_ok(int(run.falls) == 1, "the run had one fall (%d)" % int(run.falls))
	if int(got.ms) > 0:
		var why := GhostCheck.validate(_cps(&"townhouses", 0), int(got.ms), got.splits, got.g)
		_ok(why == "", "the runner's own recording passes the master's check (%s)" % why)
	run.queue_free()
	p.queue_free()
	scene.queue_free()
	Trials.clear_all()


func _board() -> MasterBoard:
	var b := MasterBoard.new()
	b.dir = DIR
	return b


func _req(op: String, map: StringName, line: int, r: Dictionary, id: String, n: String) -> Dictionary:
	return {"op": op, "map": String(map), "line": line, "ms": r.ms, "splits": Array(r.splits), "id": id, "n": n,
		"g": Marshalls.raw_to_base64((r.g as PackedFloat32Array).to_byte_array())}


func _test_board() -> void:
	var b := _board()
	var cps := _cps(&"townhouses", 0)
	var r10 := _synth(cps, 10.0)
	var r12 := _synth(cps, 12.0)
	var r9 := _synth(cps, 9.0)
	var a_id := "a".repeat(32)
	var b_id := "b".repeat(32)
	var res := b.submit(_req("submit", &"townhouses", 0, r10, a_id, "Anna"), "1.2.3.4", 1000)
	_ok(bool(res.ok) and int(res.rank) == 1 and int(res.total) == 1, "the first time is #1 of 1 (%s)" % str(res))
	res = b.submit(_req("submit", &"townhouses", 0, r9, b_id, "Bram\nX\u0007"), "1.2.3.5", 1001)
	_ok(int(res.get("rank", 0)) == 2, "a slower player is #2 (%s)" % str(res))
	res = b.submit(_req("submit", &"townhouses", 0, r9, a_id, "Anna"), "1.2.3.4", 1002)
	_ok(int(res.get("rank", 0)) == 1, "a slower time does not push you down (%s)" % str(res))
	var bd := b.board({"map": "townhouses", "line": 0, "id": a_id})
	var top: Array = bd.get("top", [])
	_ok(top.size() == 2 and int(top[0].ms) == int(r10.ms), "the board keeps your best time, not the last")
	_ok(str(top[1].n) == "BramX", "names lose control characters (%s)" % str(top[1].n))
	_ok(int((bd.get("you", {}) as Dictionary).get("rank", 0)) == 1, "the board tells you your place")
	_ok(bool(bd.get("ghost", false)), "the board says #1 has a ghost")
	res = b.submit(_req("submit", &"townhouses", 0, r12, b_id, "Bram"), "1.2.3.5", 1003)
	_ok(int(res.get("rank", 0)) == 1, "a faster time takes #1 (%s)" % str(res))
	var gh := b.ghost({"map": "townhouses", "line": 0})
	var back := MasterBoard.decode_ghost(gh.get("g", ""))
	_ok(str(gh.get("n", "")) == "Bram" and back == r12.g, "the ghost of #1 comes back as it was sent")
	var bad := _req("submit", &"townhouses", 0, _synth(cps, 45.0), "c".repeat(32), "Speedy")
	res = b.submit(bad, "1.2.3.6", 1004)
	_ok(not bool(res.ok) and str(res.err).begins_with("moved too fast"), "a run that fails the check is refused (%s)" % str(res))
	_ok(int(b.board({"map": "townhouses", "line": 0}).total) == 2, "a refused run is not on the board")
	_ok(not bool(b.board({"map": "../../etc", "line": 0}).ok), "an unknown map is no board")
	_ok(not bool(b.board({"map": "townhouses", "line": 99}).ok), "an unknown line is no board")
	_ok(not bool(b.submit(_req("submit", &"townhouses", 0, r10, "short", "X"), "1.2.3.7", 1005).ok), "a run without a player id is refused")
	# Alleen de top GHOSTS houdt een ghost.
	for i in 12:
		b.submit(_req("submit", &"townhouses", 0, _synth(cps, 7.0 - 0.2 * i), "%032d" % i, "P%d" % i), "10.0.0.%d" % i, 2000 + i)
	var files := DirAccess.get_files_at(DIR + "/ghosts/townhouses_0")
	_ok(files.size() == MasterBoard.GHOSTS, "only the top %d keep a ghost (%d files)" % [MasterBoard.GHOSTS, files.size()])
	# Na een herstart staat alles er nog, en het token staat nergens op schijf.
	var again := _board()
	_ok(int(again.board({"map": "townhouses", "line": 0}).total) == 14, "the board is on disk after a restart")
	var text := FileAccess.get_file_as_string(DIR + "/boards/townhouses_0.json")
	_ok(not text.contains(a_id), "the player token is not stored, only its hash")


func _test_daily() -> void:
	var b := _board()
	var now := int(Time.get_unix_time_from_system())
	var date := Time.get_date_string_from_unix_time(now)
	var pick := Trials.daily_pick(date)
	var map: StringName = pick.map
	var line := int(pick.line)
	var r := _synth(_cps(map, line), 10.0)
	var req := _req("submit", map, line, r, "d".repeat(32), "Dag")
	req["daily"] = date
	var res := b.submit(req, "1.2.3.8", now)
	_ok(int(res.get("daily_rank", 0)) == 1 and int(res.get("rank", 0)) >= 1, "today's line goes on the line board and the day board (%s)" % str(res))
	var bd := b.board({"map": String(map), "line": line, "daily": date})
	_ok(int(bd.get("total", 0)) == 1, "the day board has the run")
	var other := (line + 1) % Trials.load_lines(map).size()
	var wrong := _req("submit", map, other, _synth(_cps(map, other), 10.0), "d".repeat(32), "Dag")
	wrong["daily"] = date
	res = b.submit(wrong, "1.2.3.8", now)
	_ok(res.has("daily_err") and not res.has("daily_rank"), "another line is not today's line (%s)" % str(res))
	var old := Time.get_date_string_from_unix_time(now - 5 * 86400)
	var stale := req.duplicate()
	stale["daily"] = old
	res = b.submit(stale, "1.2.3.8", now)
	_ok(res.has("daily_err"), "a day five days ago is refused for the day board")
	var f := FileAccess.open(DIR + "/boards/daily_2020-01-01.json", FileAccess.WRITE)
	f.store_string("[]")
	f.close()
	b.prune_daily(now)
	_ok(not FileAccess.file_exists(DIR + "/boards/daily_2020-01-01.json"), "old day boards are removed")
	_ok(FileAccess.file_exists(DIR + "/boards/daily_%s.json" % date), "today's day board stays")


func _test_server() -> void:
	var s := MasterServer.new()
	s.board = _board()
	s.board.register(s)
	var cps := _cps(&"townhouses", 1)
	var req := _req("submit", &"townhouses", 1, _synth(cps, 10.0), "e".repeat(32), "Eva")
	req["p"] = MasterLink.PROTO
	var res := s.handle(req, "1.2.3.9", 1.0)
	_ok(bool(res.get("ok", false)) and int(res.get("rank", 0)) == 1, "the master answers submit (%s)" % str(res))
	res = s.handle({"p": MasterLink.PROTO, "op": "board", "map": "townhouses", "line": 1}, "1.2.3.9", 1.0)
	_ok(bool(res.get("ok", false)) and (res.top as Array).size() == 1, "the master answers board")
	res = s.handle({"p": MasterLink.PROTO, "op": "ghost", "map": "townhouses", "line": 1}, "1.2.3.9", 1.0)
	_ok(bool(res.get("ok", false)) and str(res.get("g", "")) != "", "the master answers ghost")
	var frame := MasterLink.encode(req)
	_ok(frame.size() < MasterLink.MAX_FRAME, "a submit fits in one frame (%d bytes)" % frame.size())
	s.free()


func _rmrf(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for d in DirAccess.get_directories_at(path):
		_rmrf(path + "/" + d)
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + "/" + f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
