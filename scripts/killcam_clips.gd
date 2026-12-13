class_name KillcamClips
extends RefCounted
## #427: bewaarde killcam-replays. Een clip is precies wat de killcam afspeelt — de snapshots, de events,
## de namen/teams en de kill-info — dus geen beeld: een bestand is een paar honderd KB. Het staat als
## één Variant (FileAccess.store_var, zonder objecten) in user://clips/<datum-tijd>.gsclip.
##
## Het formaat heeft een versienummer (VERSION). Een clip van een andere versie wordt geweigerd in plaats
## van verkeerd afgespeeld: verhoog VERSION zodra de vorm van een snapshot of event verandert op een
## manier die de killcam-afspeler niet meer leest (nieuwe velden achteraan zijn géén breuk, die leest de
## afspeler al optioneel — zie KillcamRecorder.snapshot).

const VERSION := 1
const MAGIC := "GSCLIP"
const DIR := "user://clips"
const EXT := "gsclip"
const VIDEO_EXT := "avi" # Godot's Movie Maker: MJPEG + PCM in een AVI
const MAX_BYTES := 16 * 1024 * 1024 # een echte clip is < 1 MB; groter is kapot of niet van ons

## Waar de clips staan. Alleen checks zetten dit op een eigen map, zodat ze echte clips niet raken.
static var folder := DIR


## Het pakket dat op schijf komt. `clip` is de slice die de killcam speelde (frames, events, meta,
## t_kill, info); map en modus zijn nodig om hem later in dezelfde wereld af te spelen.
static func pack(clip: Dictionary, map_id: StringName, mode: int) -> Dictionary:
	var c := clip.duplicate(true)
	c.erase("trick_id") # alleen voor de buffer van de lopende ronde
	return {
		"magic": MAGIC,
		"version": VERSION,
		"build": Game.build_version(),
		"map": String(map_id),
		"mode": mode,
		"saved_at": int(Time.get_unix_time_from_system()),
		"clip": c,
	}


## Schrijft de clip weg en geeft het pad terug ("" als er niets te bewaren valt of het schrijven faalt).
static func save(clip: Dictionary, map_id: StringName, mode: int) -> String:
	var dir := folder
	if not playable(clip):
		return ""
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return ""
	var base := Time.get_datetime_string_from_system(false).replace("-", "").replace(":", "").replace("T", "-")
	var path := "%s/%s.%s" % [dir, base, EXT]
	var n := 2
	while FileAccess.file_exists(path):
		path = "%s/%s-%d.%s" % [dir, base, n, EXT]
		n += 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_var(pack(clip, map_id, mode), false)
	f.close()
	return path


## Leest een clip. Altijd een Dictionary met "error": "" bij succes, anders de reden in gewone woorden
## ("old" = andere versie, "map" = map bestaat niet meer, "broken" = geen clip of beschadigd).
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "broken", "path": path}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() <= 0 or f.get_length() > MAX_BYTES:
		return {"error": "broken", "path": path}
	# store_var schrijft eerst de lengte (4 bytes). Klopt die niet, dan is het geen clip: niet aan
	# get_var geven, die meldt dan een engine-fout per bestand.
	if f.get_length() < 8 or f.get_32() != f.get_length() - 4:
		f.close()
		return {"error": "broken", "path": path}
	f.seek(0)
	var v: Variant = f.get_var(false)
	f.close()
	if typeof(v) != TYPE_DICTIONARY:
		return {"error": "broken", "path": path}
	var d: Dictionary = v
	if str(d.get("magic", "")) != MAGIC or typeof(d.get("version")) != TYPE_INT:
		return {"error": "broken", "path": path}
	d["path"] = path
	if int(d.version) != VERSION:
		d["error"] = "old"
		return d
	if typeof(d.get("clip")) != TYPE_DICTIONARY or not playable(d.clip):
		d["error"] = "broken"
		return d
	if not Maps.has(StringName(str(d.get("map", "")))):
		d["error"] = "map"
		return d
	d["error"] = ""
	return d


## Genoeg om af te spelen: info met een killer, minstens twee snapshots in de vorm die de afspeler leest.
static func playable(clip: Dictionary) -> bool:
	if typeof(clip.get("frames")) != TYPE_ARRAY or typeof(clip.get("events")) != TYPE_ARRAY:
		return false
	if typeof(clip.get("info")) != TYPE_DICTIONARY or typeof(clip.get("meta")) != TYPE_DICTIONARY:
		return false
	if typeof(clip.get("t_kill")) != TYPE_FLOAT and typeof(clip.get("t_kill")) != TYPE_INT:
		return false
	var frames: Array = clip.frames
	if frames.size() < 2:
		return false
	for fr in frames:
		if typeof(fr) != TYPE_ARRAY or (fr as Array).size() < 2 or typeof(fr[1]) != TYPE_DICTIONARY:
			return false
	for e in clip.events:
		if typeof(e) != TYPE_ARRAY or (e as Array).size() < 2:
			return false
	return KillcamRecorder.clip_has(clip, int((clip.info as Dictionary).get("k", 0)))


## Alle clips, nieuwste eerst. Per clip: path, error, title, sub (map · datum), saved_at en de
## bijbehorende video als die er is.
static func list() -> Array[Dictionary]:
	var dir := folder
	var out: Array[Dictionary] = []
	var da := DirAccess.open(dir)
	if da == null:
		return out
	for fn in da.get_files():
		if fn.get_extension() != EXT:
			continue
		var path := dir.path_join(fn)
		var d := read(path)
		var row := {"path": path, "error": str(d.get("error", "broken")), "saved_at": int(d.get("saved_at", 0)),
			"title": title(d), "sub": subtitle(d), "video": video_path(path)}
		if not FileAccess.file_exists(str(row.video)):
			row.video = mp4_path(path) if FileAccess.file_exists(mp4_path(path)) else ""
		elif FileAccess.file_exists(mp4_path(path)):
			row.video = mp4_path(path)
		out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.saved_at) > int(b.saved_at) if int(a.saved_at) != int(b.saved_at) else str(a.path) > str(b.path))
	return out


## "Killer → Victim" (en de combo als die er was).
static func title(d: Dictionary) -> String:
	var clip: Variant = d.get("clip")
	if typeof(clip) != TYPE_DICTIONARY or typeof((clip as Dictionary).get("info")) != TYPE_DICTIONARY:
		return "Unreadable clip"
	var info: Dictionary = clip.info
	var t := "%s  →  %s" % [str(info.get("kn", "?")), str(info.get("vn", "?"))]
	if int(info.get("bank", 0)) > 0:
		t += "  ·  %s style" % Trials.format_points(int(info.bank))
	elif bool(info.get("hs", false)):
		t += "  ·  headshot"
	return t


## "Quay · 13 Dec 21:04", of de reden waarom hij niet speelt.
static func subtitle(d: Dictionary) -> String:
	match str(d.get("error", "")):
		"old":
			return "Made with an older version (%s), can't be played" % str(d.get("build", "?"))
		"map":
			return "Map is no longer in the game"
		"broken":
			return "Damaged file"
	var when := Time.get_datetime_dict_from_unix_time(int(d.get("saved_at", 0)) + _utc_offset())
	const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s · %d %s %02d:%02d" % [Maps.display_name(StringName(str(d.map))), int(when.day),
		MONTHS[clampi(int(when.month) - 1, 0, 11)], int(when.hour), int(when.minute)]


static func _utc_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


## Waar de video van een clip terechtkomt (naast de clip, zelfde naam).
static func video_path(clip_path: String) -> String:
	return clip_path.get_basename() + "." + VIDEO_EXT


static func mp4_path(clip_path: String) -> String:
	return clip_path.get_basename() + ".mp4"


## Verwijdert de clip en zijn video's.
static func remove(clip_path: String) -> bool:
	var ok := DirAccess.remove_absolute(clip_path) == OK
	for p in [video_path(clip_path), mp4_path(clip_path)]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	return ok


# --- video (#427 punt 3) -------------------------------------------------------------------------
# Godot's Movie Maker (`--write-movie`) zit ook in de release-templates. Een tweede proces van dezelfde
# game speelt de clip met een vaste framerate af en schrijft hem weg; het spel zelf merkt er niets van.
# Daarna maakt ffmpeg er een mp4 van als het op deze computer staat; anders blijft de AVI staan.

const VIDEO_FPS := 30


## De argumenten voor het tweede proces. In de editor (of `godot --path`) moet het project erbij.
static func export_args(clip_path: String) -> PackedStringArray:
	var args := PackedStringArray()
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--write-movie", ProjectSettings.globalize_path(video_path(clip_path)),
		"--fixed-fps", str(VIDEO_FPS),
		"--", "--play-clip", ProjectSettings.globalize_path(clip_path)])
	return args


## Start de export; geeft de pid terug (-1 als dat niet lukt).
static func start_export(clip_path: String) -> int:
	return OS.create_process(OS.get_executable_path(), export_args(clip_path))


static func ffmpeg_args(clip_path: String) -> PackedStringArray:
	return PackedStringArray(["-y", "-loglevel", "error", "-i", ProjectSettings.globalize_path(video_path(clip_path)),
		"-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-c:a", "aac", "-b:a", "160k",
		"-movflags", "+faststart", ProjectSettings.globalize_path(mp4_path(clip_path))])


## Is ffmpeg te vinden? (Eén keer per sessie gevraagd.)
static var _has_ffmpeg := -1
static func has_ffmpeg() -> bool:
	if _has_ffmpeg < 0:
		var out: Array = []
		_has_ffmpeg = 1 if OS.execute("ffmpeg", PackedStringArray(["-version"]), out) == 0 else 0
	return _has_ffmpeg == 1


## Start de omzetting naar mp4 (-1 als er geen ffmpeg is).
static func start_mp4(clip_path: String) -> int:
	if not has_ffmpeg():
		return -1
	return OS.create_process("ffmpeg", ffmpeg_args(clip_path))
