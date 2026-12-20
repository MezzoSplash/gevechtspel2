extends Node
## #529: one naming rule for everything the player reads as a name (docs: AGENTS.md > Language).
## - One source per name: streak names live in StreakDefs; the HUD, Game and the kill feed read them
##   there and never type them again.
## - Names of things are Title Case; abbreviations are all caps (SMG, UAV, TDM); RCXplodie (#146) keeps
##   its own spelling. HUD titles are made with to_upper() from that one name.
## - The kill feed never shows one name for two different things, and a frag is a "Frag" everywhere.
##   godot --headless --path . res://tools/check_names.tscn   → "NAMES CHECK: OK"
var fails := 0
const SMALL_WORDS := ["the", "of", "for"]
## Files that may spell a streak name as text: the catalog itself, and the trick words (their own
## table of CAPS labels, Style.LABELS, which a const cannot build with to_upper()).
const NAME_SOURCES := ["res://shared/streak_defs.gd", "res://shared/style.gd"]


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _title_case(n: String) -> bool:
	if n == StreakDefs.RCXD_NAME:
		return true
	var words := n.split(" ", false)
	if words.is_empty():
		return false
	for i in words.size():
		var w := words[i]
		if i > 0 and w in SMALL_WORDS:
			continue
		var cap := RegEx.create_from_string("^[A-Z][a-z0-9]*$").search(w) != null
		var abbr := RegEx.create_from_string("^[A-Z0-9]{2,}$").search(w) != null
		if not (cap or abbr):
			return false
	return true


func _scan(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(d), out)


func _ready() -> void:
	# 1) Every name the player reads is Title Case or an abbreviation.
	var names := {} # shown name -> source id, for the kill feed
	for d in Weapon.LOADOUT:
		var n: String = (d as WeaponDef).display_name
		_ok(_title_case(n), "weapon %s: \"%s\"" % [d.id, n])
		names[n] = names.get(n, []) + [String(d.id)]
	for id in Game._KILL_SOURCE_NAMES:
		var n := Game.weapon_display_name(id)
		_ok(_title_case(n), "kill source %s: \"%s\"" % [id, n])
		names[n] = names.get(n, []) + [String(id)]
	for s in StreakDefs.CATALOG:
		_ok(_title_case(str(s.name)), "streak %s: \"%s\"" % [s.id, s.name])
	for i in Game.MODE_NAMES.size():
		_ok(_title_case(Game.MODE_NAMES[i]) and _title_case(Game.MODE_SHORT_NAMES[i]),
			"mode %d: \"%s\" / \"%s\"" % [i, Game.MODE_NAMES[i], Game.MODE_SHORT_NAMES[i]])
	for id in Maps.INFO:
		_ok(_title_case(Maps.display_name(id)), "map %s: \"%s\"" % [id, Maps.display_name(id)])
	for c in PlayerClasses.DEFAULTS:
		_ok(_title_case(str(c.name)), "class \"%s\"" % c.name)

	# 2) The kill feed: one name, one thing. A frag is "Frag" in the feed as in the class editor.
	for n in names:
		_ok((names[n] as Array).size() == 1, "kill feed name \"%s\" is used once (%s)" % [n, names[n]])
	_ok(Game.weapon_display_name(&"grenade") == PlayerClasses.GRENADE_NAMES[&"frag"],
		"grenade kill reads \"%s\" like the class editor's \"%s\"" % [Game.weapon_display_name(&"grenade"), PlayerClasses.GRENADE_NAMES[&"frag"]])

	# 3) Streak names have one source.
	_ok(Game.RCXD_DISPLAY_NAME == StreakDefs.name_of(&"rcxd"), "Game.RCXD_DISPLAY_NAME follows StreakDefs")
	_ok(Game.weapon_display_name(&"rcxd") == StreakDefs.name_of(&"rcxd"), "an RCXplodie kill shows the streak name")
	var files: Array = []
	_scan("res://scripts", files)
	_scan("res://shared", files)
	for f in files:
		if f in NAME_SOURCES:
			continue
		var src := FileAccess.get_file_as_string(f)
		for s in StreakDefs.CATALOG:
			for spelled in {str(s.name): 0, str(s.name).to_upper(): 0}:
				var lit := "\"%s\"" % spelled
				if src.contains(lit):
					_ok(false, "%s types the streak name %s; read StreakDefs.name_of()" % [f.get_file(), lit])

	print("NAMES CHECK: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	get_tree().quit(1 if fails > 0 else 0)
