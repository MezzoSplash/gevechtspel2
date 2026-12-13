class_name MasterBoard
extends RefCounted
## #426: de online ranglijsten op de master server. Per Trials-lijn één lijst (`<map>_<lijn>`) en per
## dag één voor de dagelijkse uitdaging (`daily_<datum>`), elk met de beste tijd per speler.
##
## Opslag in `dir` (standaard user://master): `boards/<sleutel>.json` met de top TOP, en
## `ghosts/<sleutel>/<speler>.bin` met de ghost van de top GHOSTS (zelfde formaat als Trials.save_ghost).
## Een speler is een willekeurig token uit zijn settings ([trials] online_id); de master bewaart alleen
## een hash ervan, zodat de lijst zelf niets oplevert om je plek mee over te nemen.
##
## Verzoeken (via MasterServer.handlers, zie MasterLink):
##   submit {map, line, ms, splits, g, id, n, daily?}  een run; g = de ghost (base64 van float32's).
##                                   Antwoord {rank, total} en bij een dagrun {daily_rank, daily_total}.
##   board  {map, line | daily, id?} {top: [{n, ms}], total, you?: {rank, ms}, ghost: bool}
##   ghost  {map, line | daily}      de ghost van #1: {n, ms, g}

const TOP := 100
const SHOW := 10 # zoveel regels gaan mee met `board`
const GHOSTS := 10
const DAILY_KEEP_DAYS := 14
const NAME_MAX := 24 # Game.NAME_MAX

var dir := "user://master"
var _boards := {} # sleutel -> Array van {id, n, ms, t}, gesorteerd
var _lines := {} # map -> Trials.load_lines(map)


func register(server: Node) -> void:
	server.handlers["submit"] = func(req: Dictionary, ip: String) -> Dictionary: return submit(req, ip, _now())
	server.handlers["board"] = func(req: Dictionary, _ip: String) -> Dictionary: return board(req)
	server.handlers["ghost"] = func(req: Dictionary, _ip: String) -> Dictionary: return ghost(req)
	DirAccess.make_dir_recursive_absolute(dir + "/boards")
	prune_daily(_now())


func _now() -> int:
	return int(Time.get_unix_time_from_system())


func submit(req: Dictionary, ip: String, now: int) -> Dictionary:
	var key := line_key(req)
	if key == "":
		return {"ok": false, "err": "no such line"}
	var id := str(req.get("id", ""))
	if id.length() < 16 or id.length() > 64:
		return {"ok": false, "err": "no player id"}
	var ms := int(req.get("ms", 0))
	var splits := PackedInt32Array()
	var raw_splits: Variant = req.get("splits", [])
	if typeof(raw_splits) != TYPE_ARRAY or (raw_splits as Array).size() > 64:
		return {"ok": false, "err": "bad splits"}
	for s in raw_splits:
		splits.append(int(s))
	var g := decode_ghost(req.get("g", ""))
	var cps: Array = lines_of(StringName(str(req.get("map", ""))))[int(req.get("line", 0))].checkpoints
	var why := GhostCheck.validate(cps, ms, splits, g)
	if why != "":
		print("MASTER: run refused from %s on %s: %s" % [ip, key, why])
		return {"ok": false, "err": why}
	var pid := id.sha256_text().left(16)
	var name := MasterLink.clean_label(req.get("n", ""), "Player").left(NAME_MAX)
	var out := {"ok": true}
	out["rank"] = _put(key, pid, name, ms, g, now)
	out["total"] = (_load(key) as Array).size()
	var date := str(req.get("daily", ""))
	if date != "":
		var dkey := daily_key(req, now)
		if dkey == "":
			out["daily_err"] = "not today's line"
		else:
			out["daily_rank"] = _put(dkey, pid, name, ms, g, now)
			out["daily_total"] = (_load(dkey) as Array).size()
			prune_daily(now)
	print("MASTER: run %s %s by %s, rank %d" % [key, Trials.format_ms(ms), name, int(out.rank)])
	return out


func board(req: Dictionary) -> Dictionary:
	var key := _key_for(req)
	if key == "":
		return {"ok": false, "err": "no such line"}
	var list: Array = _load(key)
	var top: Array = []
	for e in list.slice(0, SHOW):
		top.append({"n": e.n, "ms": e.ms})
	var out := {"ok": true, "top": top, "total": list.size(), "ghost": not list.is_empty() and
		FileAccess.file_exists(_ghost_path(key, str(list[0].id)))}
	var id := str(req.get("id", ""))
	if id != "":
		var pid := id.sha256_text().left(16)
		for i in list.size():
			if list[i].id == pid:
				out["you"] = {"rank": i + 1, "ms": list[i].ms}
				break
	return out


func ghost(req: Dictionary) -> Dictionary:
	var key := _key_for(req)
	if key == "":
		return {"ok": false, "err": "no such line"}
	var list: Array = _load(key)
	if list.is_empty():
		return {"ok": false, "err": "empty board"}
	var data := Trials.read_ghost_file(_ghost_path(key, str(list[0].id)))
	if data.is_empty():
		return {"ok": false, "err": "no ghost"}
	return {"ok": true, "n": list[0].n, "ms": list[0].ms, "g": Marshalls.raw_to_base64(data.to_byte_array())}


## Een lijst of een dag: `daily` in het verzoek kiest de daglijst (alleen voor de lijn van die dag).
func _key_for(req: Dictionary) -> String:
	if str(req.get("daily", "")) != "":
		return daily_key(req, _now())
	return line_key(req)


## "<map>_<lijn>" als die lijn bestaat, anders "". De map komt uit Maps.ORDER, dus nooit een pad.
func line_key(req: Dictionary) -> String:
	var map := StringName(str(req.get("map", "")))
	var line := int(req.get("line", -1))
	if not Trials.maps().has(map) or line < 0 or line >= lines_of(map).size():
		return ""
	return "%s_%d" % [map, line]


## "daily_<datum>" als de datum binnen een dag van vandaag (UTC) ligt en map/lijn die van die dag zijn.
## Een dag speling: de speler rekent in zijn eigen tijdzone.
func daily_key(req: Dictionary, now: int) -> String:
	var date := str(req.get("daily", ""))
	var re := RegEx.create_from_string("^\\d{4}-\\d{2}-\\d{2}$")
	if re.search(date) == null:
		return ""
	var day := Trials.day_number(date)
	if absi(day - int(floor(float(now) / 86400.0))) > 1:
		return ""
	var pick := Trials.daily_pick(date)
	if pick.is_empty() or "%s_%d" % [pick.map, int(pick.line)] != line_key(req):
		return ""
	return "daily_" + date


func lines_of(map: StringName) -> Array:
	if not _lines.has(map):
		_lines[map] = Trials.load_lines(map)
	return _lines[map]


static func decode_ghost(raw: Variant) -> PackedFloat32Array:
	if typeof(raw) != TYPE_STRING or (raw as String).length() > MasterLink.MAX_FRAME:
		return PackedFloat32Array()
	var bytes := Marshalls.base64_to_raw(raw)
	if bytes.size() % 4 != 0:
		return PackedFloat32Array()
	return bytes.to_float32_array()


## Zet een tijd op de lijst (alleen als het de beste van die speler is). Geeft de plek (1 = eerste), of
## 0 als de tijd buiten de top valt.
func _put(key: String, pid: String, name: String, ms: int, g: PackedFloat32Array, now: int) -> int:
	var list: Array = _load(key)
	var at := -1
	for i in list.size():
		if list[i].id == pid:
			at = i
			break
	if at >= 0 and int(list[at].ms) <= ms:
		list[at].n = name
		_save(key, list)
		return at + 1
	if at >= 0:
		list.remove_at(at)
	list.append({"id": pid, "n": name, "ms": ms, "t": now})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.ms) < int(b.ms) or (int(a.ms) == int(b.ms) and int(a.t) < int(b.t)))
	if list.size() > TOP:
		list.resize(TOP)
	_save(key, list)
	var rank := 0
	for i in list.size():
		if list[i].id == pid:
			rank = i + 1
	if rank > 0 and rank <= GHOSTS:
		DirAccess.make_dir_recursive_absolute("%s/ghosts/%s" % [dir, key])
		Trials.write_ghost_file(_ghost_path(key, pid), g)
	_prune_ghosts(key, list)
	return rank


## Alleen de top GHOSTS houdt een ghost.
func _prune_ghosts(key: String, list: Array) -> void:
	var keep := {}
	for e in list.slice(0, GHOSTS):
		keep[str(e.id) + ".bin"] = true
	var gdir := "%s/ghosts/%s" % [dir, key]
	if not DirAccess.dir_exists_absolute(gdir):
		return
	for f in DirAccess.get_files_at(gdir):
		if not keep.has(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(gdir + "/" + f))


## Daglijsten ouder dan DAILY_KEEP_DAYS gaan weg, met hun ghosts.
func prune_daily(now: int) -> void:
	var today := int(floor(float(now) / 86400.0))
	for f in DirAccess.get_files_at(dir + "/boards"):
		if not f.begins_with("daily_") or not f.ends_with(".json"):
			continue
		var key := f.get_basename()
		if today - Trials.day_number(key.substr(6)) <= DAILY_KEEP_DAYS:
			continue
		DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/boards/%s" % [dir, f]))
		var gdir := "%s/ghosts/%s" % [dir, key]
		if DirAccess.dir_exists_absolute(gdir):
			for g in DirAccess.get_files_at(gdir):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(gdir + "/" + g))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(gdir))
		_boards.erase(key)


func _ghost_path(key: String, pid: String) -> String:
	return "%s/ghosts/%s/%s.bin" % [dir, key, pid]


func _load(key: String) -> Array:
	if _boards.has(key):
		return _boards[key]
	var list: Array = []
	var path := "%s/boards/%s.json" % [dir, key]
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(data) == TYPE_ARRAY:
		for e in data:
			if typeof(e) == TYPE_DICTIONARY and (e as Dictionary).has_all(["id", "n", "ms", "t"]):
				list.append({"id": str(e.id), "n": str(e.n), "ms": int(e.ms), "t": int(e.t)})
	_boards[key] = list
	return list


func _save(key: String, list: Array) -> void:
	_boards[key] = list
	DirAccess.make_dir_recursive_absolute(dir + "/boards")
	var f := FileAccess.open("%s/boards/%s.json" % [dir, key], FileAccess.WRITE)
	if f == null:
		printerr("MASTER: cannot write board %s" % key)
		return
	f.store_string(JSON.stringify(list))
	f.close()
