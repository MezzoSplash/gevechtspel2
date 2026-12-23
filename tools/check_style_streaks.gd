extends Node
## #494: in a style mode a streak costs style points, not kills; in every other mode nothing changed.

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	print(("  PASS " if cond else "  FAIL ") + what)
	if not cond:
		_fails += 1


func _reset(mode: int) -> void:
	Game.mode = mode
	Game.streak_progress = {}
	Game.style_progress = {}
	Game.kill_progress = {}
	Game.streak_charges = {}
	Game.streak_earned = {}
	Game.streak_choices = {7: [&"uav"], -7: [&"uav"]}


func _radar(peer: int) -> bool:
	return (int(Game.streak_charges.get(peer, 0)) & Game.CHARGE_RADAR) != 0


func _ready() -> void:
	await get_tree().process_frame

	# 1. Style FFA: 400 style points bank the UAV, without a single kill.
	_reset(Game.MODE_STYLE_FFA)
	Streaks.bump_style(Game, 7, 399)
	_ok(not _radar(7), "399 style: the UAV is not banked yet")
	Streaks.bump_style(Game, 7, 1)
	_ok(_radar(7), "400 style: the UAV is banked (%d)" % int(Game.streak_charges.get(7, 0)))
	_ok(int(Game.kill_progress.get(7, 0)) == 0, "and it took no kills (%d)" % int(Game.kill_progress.get(7, 0)))

	# 2. Style FFA: three kills do not bank it (that is the bug this issue fixes).
	_reset(Game.MODE_STYLE_FFA)
	for _i in 3:
		Streaks.bump_streak(Game, 7, 8)
	_ok(not _radar(7), "three kills in a style mode bank nothing")
	_ok(int(Game.kill_progress.get(7, 0)) == 3, "but #151 still counts them (%d)" % int(Game.kill_progress.get(7, 0)))

	# 3. A death clears the style counter and an already banked charge stays.
	_reset(Game.MODE_STYLE_FFA)
	Streaks.bump_style(Game, 7, 400)
	_ok(int(Game.style_progress.get(7, 0)) == 400, "the style counter is 400")
	Streaks.bump_streak(Game, 8, 7) # someone kills 7
	_ok(int(Game.style_progress.get(7, 0)) == 0, "a death clears the style counter")
	_ok(_radar(7), "the banked UAV survives the death")

	# 4. TDM is untouched: three kills bank the UAV, style points do nothing.
	_reset(Game.MODE_TDM)
	for _i in 3:
		Streaks.bump_streak(Game, 7, 8)
	_ok(_radar(7), "TDM: three kills still bank the UAV")
	_reset(Game.MODE_TDM)
	Streaks.bump_style(Game, 7, 5000)
	_ok(not _radar(7), "TDM: 5000 style points bank nothing")

	# 5. Bots earn the same way (negative peer id), except LOS which they never pilot.
	_reset(Game.MODE_STYLE_FFA)
	Game.streak_choices = {-7: [&"uav"]}
	Streaks.bump_style(Game, -7, 400)
	_ok((int(Game.streak_charges.get(-7, 0)) & StreakDefs.bit(StreakDefs.bot_ids(-7)[0])) != 0, "a bot banks its 3-kill streak on style too")

	# 6. A new round clears the style counter and the #151 kill count (the bug this check was missing).
	_reset(Game.MODE_STYLE_FFA)
	Streaks.bump_style(Game, 7, 1500)
	for _i in 5:
		Streaks.bump_streak(Game, 7, 8) # kills bank nothing here, but #151 counts them
	_ok(int(Game.streak_charges.get(7, 0)) > 0, "before the round flip 1500 style banked something")
	Streaks.clear_round_streaks(Game)
	_ok(int(Game.style_progress.get(7, 0)) == 0, "a new round clears the style counter (%d)" % int(Game.style_progress.get(7, 0)))
	_ok(int(Game.kill_progress.get(7, 0)) == 0, "and the #151 kill count (%d)" % int(Game.kill_progress.get(7, 0)))
	Streaks.bump_style(Game, 7, 1)
	_ok(not _radar(7), "one style point in the new round banks nothing (%d)" % int(Game.streak_charges.get(7, 0)))

	print("STYLE STREAK CHECK ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)
