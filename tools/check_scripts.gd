extends Node
## Every script has to parse, all the time. `--import` only (re)parses files whose import cache is
## stale, so a broken script can slip through an incremental run: the RC-XD blast split (#474) left
## a missing constant that `check_rcxd` never loaded, and only a fresh `--import` printed the Parse
## Error. This walks every .gd under scripts/, shared/ and tools/ and loads it, which compiles the
## script and fails loudly on a parse error instead of at the first player who touches that path.

const DIRS := ["res://scripts", "res://shared", "res://tools"]

var fails := 0
var checked := 0
var bad: PackedStringArray = []


func _ready() -> void:
	for d in DIRS:
		_walk(d)
	print("SCRIPTS CHECK: %s (%d scripts, %d failed)" % ["OK" if bad.is_empty() else "FAILED", checked, bad.size()])
	for b in bad:
		print("  FAIL %s" % b)
	get_tree().quit(0 if bad.is_empty() else 1)


func _walk(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		bad.append("%s (cannot open)" % path)
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full := "%s/%s" % [path, name]
		if dir.current_is_dir():
			_walk(full)
		elif name.ends_with(".gd"):
			checked += 1
			# load() hands back the GDScript even when it does not compile; can_instantiate() is
			# false exactly for a script that failed to parse (and reload() would return
			# ERR_PARSE_ERROR), so that is the test that actually catches a broken file.
			var s := load(full) as Script
			if s == null or not s.can_instantiate():
				bad.append(full)
		name = dir.get_next()
	dir.list_dir_end()
