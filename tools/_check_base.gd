extends Node
## Shared base for the headless checks (#530). A check `extends "res://tools/_check_base.gd"`, calls
## `_ok(cond, msg)` per assertion and `finish()` at the end; `fails` counts the misses. Path-based on
## purpose: tools/ is left out of the export, so a class_name here would dangle in the shipped class cache.

var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


## Quits with exit code 1 when any `_ok` failed, else 0. run_checks.sh reads only the exit code.
func finish() -> void:
	get_tree().quit(1 if fails > 0 else 0)
