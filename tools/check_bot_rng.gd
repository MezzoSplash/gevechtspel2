extends SceneTree
## #404: bot gameplay must not draw from the global random generator. That generator is shared with
## presentation (gun pitch, camera shake, particles, footsteps), whose number of draws differs run to
## run, so every gameplay draw after it shifted and the bot trace was never byte-identical. Bots use
## their own `BotBrain.rng` (seeded from the peer id) instead.
## Reads scripts/bot_*.gd as text and fails on a bare randf()/randf_range()/randi()/randi_range().
##   godot --headless --path . -s res://tools/check_bot_rng.gd   → "BOT RNG CHECK OK"

const PATTERN := "randf\\(|randf_range\\(|randi\\(|randi_range\\("
const ALLOWED_PREFIX := ["rng.", "_rng.", "Game.rng().", "g.rng().", ".rng."]

var fails := 0
var files := 0
var hits := 0


func _initialize() -> void:
	_check_dir("res://scripts")
	_ok(files >= 6, "scanned the bot scripts (%d files)" % files)
	_ok(hits >= 15, "found the rng calls to look at (%d)" % hits)
	print("BOT RNG CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(0 if fails == 0 else 1)


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _check_dir(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.begins_with("bot_") and f.ends_with(".gd"):
			_check_file(dir.path_join(f))
	for sub in d.get_directories():
		_check_dir(dir.path_join(sub))


func _check_file(path: String) -> void:
	files += 1
	var re := RegEx.create_from_string(PATTERN)
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for i in lines.size():
		var line := lines[i]
		var code := line.strip_edges()
		if code.begins_with("#"):
			continue # a doc line may name the function it replaced
		for m in re.search_all(line):
			hits += 1
			var before := line.substr(0, m.get_start())
			var ok := false
			for prefix in ALLOWED_PREFIX:
				if before.ends_with(prefix):
					ok = true
					break
			if not ok:
				_ok(false, "%s:%d uses the global rng: %s" % [path.get_file(), i + 1, code])
