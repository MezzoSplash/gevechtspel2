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
var no_code: PackedStringArray = [] # checks that end with a bare quit(): green on their own, whatever they found


func _ready() -> void:
	for d in DIRS:
		_walk(d)
	var ok := bad.is_empty() and no_code.is_empty()
	print("SCRIPTS CHECK: %s (%d scripts, %d failed, %d checks without an exit code)" % ["OK" if ok else "FAILED", checked, bad.size(), no_code.size()])
	for b in bad:
		print("  FAIL %s" % b)
	for c in no_code:
		print("  FAIL %s ends with quit() and no exit code" % c)
	get_tree().quit(0 if ok else 1)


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
			elif name.begins_with("check_") and _bare_quit(s.source_code):
				no_code.append(full)
		name = dir.get_next()
	dir.list_dir_end()


## A line of code (not a comment) that quits without saying how it went.
func _bare_quit(source: String) -> bool:
	for line in source.split("\n"):
		if line.get_slice("#", 0).strip_edges() in ["quit()", "get_tree().quit()"]:
			return true
	return false
