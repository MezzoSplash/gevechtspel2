extends SceneTree
## #457/#141 headless: a flood of refused claims may cost almost no server.log space. One line for the
## first correction, then at most one summary per peer per 30 s, and the rest flushed at leave —
## while the counter keeps every single one.
##   godot --headless --path . -s res://tools/check_correction_log.gd   → "CORRECTION LOG CHECK OK"
var _fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		_fails += 1


func _init() -> void:
	CorrectionLog.reset()
	var t0 := 1_000_000
	# 1. The first correction of a peer is logged at once.
	var lines: Array[String] = []
	var first := CorrectionLog.note(7, 12.0, t0)
	if first != "":
		lines.append(first)
	_ok(first.contains(" first=1") and first.contains("peer=7"),
		"the first correction of a peer is its own line")
	# 2. Two hundred refused claims in ten seconds: nothing further is printed, but all are counted.
	var printed := 0
	for i in 199:
		var line := CorrectionLog.note(7, 5.0 + float(i) * 0.1, t0 + 1000 + i * 50)
		if line != "":
			printed += 1
			lines.append(line)
	_ok(printed == 0, "199 more corrections in 10 s print nothing (%d lines)" % printed)
	_ok(CorrectionLog.counted(7) == 200, "the tracker keeps them all (%d of 200)" % CorrectionLog.counted(7))
	# 3. At leave the pending ones come out as one line, so 200 claims cost two lines in total.
	var leave := CorrectionLog.flush(7)
	if leave != "":
		lines.append(leave)
	_ok(leave.contains(" count=199") and leave.contains("max_dist=24.8m"),
		"at leave one summary line carries the pending ones and the largest distance")
	_ok(lines.size() == 2,
		"200 refused claims in 10 s cost 2 log lines in total (%d)" % lines.size())

	# 4. A window that elapses rolls over: the next note closes the old window with its count.
	CorrectionLog.reset()
	var again := CorrectionLog.note(8, 3.0, t0)
	CorrectionLog.note(8, 4.0, t0 + 10)
	var after_window := CorrectionLog.note(8, 6.0, t0 + CorrectionLog.WINDOW_MS + 100)
	_ok(again != "" and after_window.contains(" count=2") and not after_window.contains(" first=1"),
		"after the window a summary closes it (count=2) and the next window starts")
	_ok(CorrectionLog.counted(8) == 3, "the counter also keeps the corrections before the window")
	# 5. Leave with nothing pending prints nothing.
	CorrectionLog.reset()
	CorrectionLog.note(9, 1.0, t0)
	CorrectionLog.flush(9)
	_ok(CorrectionLog.flush(9) == "", "a second leave for the same peer prints nothing")

	# 6. Peers are independent: another peer still gets its own first line.
	_ok(CorrectionLog.note(10, 2.0, t0 + 50).contains(" peer=10"),
		"a second peer gets its own first line")

	# 7. Both shapes are one for grep: `[net] <ts> correction peer=N ...`.
	CorrectionLog.reset()
	var shapes: Array = [CorrectionLog.note(11, 2.0, t0), CorrectionLog.note(11, 3.0, t0 + 40), CorrectionLog.flush(11)]
	var all_valid := true
	for line in shapes:
		if line == "":
			continue
		if not line.begins_with("[net] ") or not line.contains(" correction peer="):
			all_valid = false
	_ok(all_valid, "both line shapes start with [net] and carry peer=N")

	print("CORRECTION LOG CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(0 if _fails == 0 else 1)
