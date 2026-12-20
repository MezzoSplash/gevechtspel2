extends Node
## #530: AGENTS.md holds rules, not history. Fails when it grows past its line budget, when the
## "Recent work" log comes back, or when it names a check or net script that does not exist
## (a renamed or deleted check would leave a rule pointing at nothing).

const DOC := "res://AGENTS.md"
const MAX_LINES := 260

var _fails := 0


func _ready() -> void:
	var text := FileAccess.get_file_as_string(DOC)
	if text.is_empty():
		_fail("cannot read %s" % DOC)
		_finish()
		return
	var lines := text.split("\n")
	if lines.size() > MAX_LINES:
		_fail("AGENTS.md has %d lines, budget %d: move history to docs/ARCHIVE-recent-work.md" % [lines.size(), MAX_LINES])
	else:
		print("PASS AGENTS.md %d/%d lines" % [lines.size(), MAX_LINES])
	if text.contains("\n## Recent work"):
		_fail("a \"Recent work\" section is back: the story goes in the PR, a lasting rule under \"Rules from past work\"")
	_check_names(text)
	_finish()


## Every `check_x` or `tools/check_x` / `tools/net_x.sh` that opens a code span must exist.
func _check_names(text: String) -> void:
	var re := RegEx.new()
	re.compile("`(?:tools/)?(check_[a-z0-9_]+|net_[a-z0-9_]+\\.sh)[` ]")
	var seen := {}
	for m in re.search_all(text):
		var name := m.get_string(1)
		if seen.has(name):
			continue
		seen[name] = true
		var path := "res://tools/" + (name if name.ends_with(".sh") else name + ".gd")
		if not FileAccess.file_exists(path):
			_fail("AGENTS.md names %s, but %s does not exist" % [name, path])
	if seen.size() < 10:
		_fail("only %d check names found: the pattern no longer matches the file" % seen.size())
	else:
		print("PASS %d named checks exist" % seen.size())


func _fail(msg: String) -> void:
	_fails += 1
	print("FAIL ", msg)


func _finish() -> void:
	if _fails > 0:
		print("check_agents_doc: %d FAIL" % _fails)
		get_tree().quit(1)
	else:
		print("check_agents_doc: OK")
		get_tree().quit(0)
