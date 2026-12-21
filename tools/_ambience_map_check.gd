extends "res://tools/_check_base.gd"
## Shared by the per-map ambience checks (check_amb_<map>.gd, #548-#552). check_ambience already holds every
## single source under a step at its own distance; this adds what one map promises: its own bed, the named
## point sources inside the map, its one-shots, reverb zones that cover the right rooms, and the whole mix
## (bed plus every point source at once) under an enemy step at every spawn. A headless run builds nothing.

const STEP_PATH := "res://assets/sounds/step.wav"
const STEP_DB := -9.0 # an enemy step (PawnFeel), as in check_ambience
const STEP_UNIT := 7.0
const MAX_DB := 3.0
## At a spawn the whole ambience stays this far under an enemy step at AmbienceDefs.BED_REF_M (8 m).
const MIX_MARGIN_DB := 3.0

var _mean_cache := {}


## `want`: points (names that must be there), oneshots (file names), zones ([position, preset] probes,
## preset &"" for a spot that must stay dry), bounds (AABB every point source sits in).
func check_map(id: StringName, want: Dictionary) -> void:
	var cfg := AmbienceDefs.config(id)
	print("-- %s: bed" % id)
	var bed := str(cfg.get("bed", ""))
	_ok(bed != AmbienceDefs.AIR_BED and ResourceLoader.exists(bed), "%s has its own bed (%s)" % [id, bed.get_file()])

	print("-- %s: point sources" % id)
	var points: Array = cfg.get("points", [])
	var names := points.map(func(p: Dictionary) -> String: return str(p.get("name", "")))
	for n: String in want.get("points", []):
		_ok(names.has(n), "%s: point source %s is there" % [id, n])
	var bounds: AABB = want.get("bounds", AABB())
	for p: Dictionary in points:
		_ok(bounds.has_point(p.pos), "%s/%s at %s sits inside the map" % [id, p.name, p.pos])

	print("-- %s: one-shots" % id)
	var files: Array = cfg.get("oneshots", {}).get("sounds", []).map(func(f: String) -> String: return f.get_file())
	for f: String in want.get("oneshots", []):
		_ok(files.has(f), "%s: one-shot %s is there" % [id, f])

	print("-- %s: reverb zones" % id)
	var zones: Array = cfg.get("zones", [])
	var rz := ReverbZones.new()
	rz.setup(zones)
	_ok(not zones.is_empty() and rz.zones.size() == zones.size(), "%s: %d reverb zones, all valid" % [id, zones.size()])
	for probe: Array in want.get("zones", []):
		var got := rz.preset_at(probe[0])
		_ok(got == probe[1], "%s: at %s the room is %s (%s)" % [id, probe[0], probe[1] if probe[1] != &"" else "dry", got if got != &"" else "dry"])
	rz.free()

	print("-- %s: the mix at every spawn" % id)
	var step_loud := _loud_db(STEP_PATH)
	var cap := step_loud + gain_3d(AmbienceDefs.BED_REF_M, STEP_UNIT, STEP_DB) - MIX_MARGIN_DB
	var spots: Array = Maps.ffa_spawns(id).duplicate()
	spots.append_array(Maps.team_spawns(id, 0))
	spots.append_array(Maps.team_spawns(id, 1))
	var worst := -INF
	var worst_at := Vector3.ZERO
	for s in spots:
		var at: Vector3 = s if s is Vector3 else (s as Dictionary).get("pos", Vector3.ZERO)
		var total := mix_db(cfg, at + Vector3(0, 1.6, 0))
		if total > worst:
			worst = total
			worst_at = at
	_ok(spots.size() > 0 and worst <= cap,
		"%s: loudest spawn %s hears the ambience at %.1f dB, under a step at %d m (max %.1f)" % [id, worst_at, worst, int(AmbienceDefs.BED_REF_M), cap])

	print("-- %s: headless" % id)
	var host := Node3D.new()
	add_child(host)
	_ok(MapAmbience.attach(host, id) == null and host.get_child_count() == 0, "%s: a headless run builds no ambience" % id)
	host.free()


## Bed plus every point source (looping or not) heard at `at`, as one power sum in dB.
func mix_db(cfg: Dictionary, at: Vector3) -> float:
	var power := 0.0
	var bed := str(cfg.get("bed", ""))
	if bed != "":
		power += db_to_linear(_mean_db(bed) + float(cfg.get("bed_db", AmbienceDefs.BED_DB))) ** 2
	for p: Dictionary in cfg.get("points", []):
		var d := maxf(at.distance_to(p.pos), 0.5)
		if d > float(p.get("max", 40.0)):
			continue
		power += db_to_linear(_mean_db(str(p.sound)) + gain_3d(d, float(p.get("unit", 4.0)), float(p.get("db", -6.0)))) ** 2
	return linear_to_db(sqrt(power))


static func gain_3d(d: float, unit: float, vol_db: float) -> float:
	var r := d / unit
	return minf(linear_to_db(1.0 / (r * r + 0.0001)) + vol_db, MAX_DB)


func _mean_db(path: String) -> float:
	return _levels(path).x


func _loud_db(path: String) -> float:
	return _levels(path).y


## Mean and loudest-50-ms level of a mono 16-bit WAV, read from the raw file.
func _levels(path: String) -> Vector2:
	if _mean_cache.has(path):
		return _mean_cache[path]
	var b := FileAccess.get_file_as_bytes(path)
	var out := Vector2(-INF, -INF)
	var rate := b.decode_u32(24) if b.size() >= 44 else 44100
	var i := 12
	while i + 8 <= b.size():
		var size := b.decode_u32(i + 4)
		if b.slice(i, i + 4).get_string_from_ascii() == "data":
			var n := mini(size, b.size() - i - 8) / 2
			var sq := PackedFloat64Array()
			sq.resize(n + 1)
			var sum := 0.0
			for k in n:
				var x := b.decode_s16(i + 8 + k * 2) / 32768.0
				sum += x * x
				sq[k + 1] = sum
			var win := mini(int(0.05 * rate), n)
			var loud := 0.0
			for k in range(0, n - win + 1, 64):
				loud = maxf(loud, (sq[k + win] - sq[k]) / win)
			out = Vector2(linear_to_db(sqrt(sum / maxi(n, 1))), linear_to_db(sqrt(loud)))
			break
		i += 8 + size + (size & 1)
	_mean_cache[path] = out
	return out
