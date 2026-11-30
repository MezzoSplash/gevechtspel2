extends "res://scripts/trials_run.gd"
## #429: de movement-tutorial. Zelfde machine als Trials (checkpoints, klok, markers, ghost), maar met
## een poort per stap: een checkpoint telt pas als de speler de techniek sinds het vorige checkpoint
## echt deed. De technieken komen uit de pawn zelf - Player.is_sliding(), is_diving(), move_fx,
## walljumps, is_surfing(), is_grappling() - dus dezelfde bron als de chip van de speed meter.
##
## De baan zelf staat in scripts/tutorial_course.gd, de tekst en de vlag in shared/tutorial.gd.
signal step_changed(index: int, prompt: String)
signal step_passed(index: int)
signal free_roam_started

const COURSE_SCRIPT := "res://scripts/tutorial_course.gd"
## Onder deze hoogte ben je naast de baan gevallen (de baan hangt op 60 m).
const FALL_Y := 35.0 # onder de laagste vloer van de baan (BASIS + LOW2 = 42,5)

var steps: Array = []
var done: Array = [] # per stap: techniek gezien sinds het vorige checkpoint
var _seen := {}
var _walljumps := 0
## Na de finish (playtest): van de baan springen zet je boven het midden van Townhouses neer, en dan
## loop je vrij rond om dingen te proberen. R brengt je terug naar de start van de les.
const FREE_ROAM_DROP := Vector3(8.0, 24.0, 6.0) # boven de oostkade bij de ophaalbrug (open vloer, geen portaalbalk)
var free_roam := false
var _course: Node3D


func setup(node: Node3D, pawn: Player, map: StringName, line := 0) -> bool:
	# Eerst de baan neerzetten, zodat de vloerprobe van de runner hem al ziet.
	map_node = node
	_spawn_course()
	# De tutorial draait op Townhouses als map (spawns en HUD kloppen dan), maar leest zijn eigen lijn.
	var ok: bool = super.setup(node, pawn, Tutorial.MAP_ID, 0)
	if not ok:
		return false
	_steps_from_line()
	_spawn_course()
	_seen.clear()
	_walljumps = player.walljumps if player != null else 0
	step_changed.emit(0, current_prompt())
	return true


func _steps_from_line() -> void:
	steps = current_line().get("steps", [])
	done.clear()
	for i in steps.size():
		done.append(i == 0) # de start hoort bij het begin


## De baan als losse node in de wereld: geen wijziging aan de map zelf.
func _spawn_course() -> void:
	if _course != null and is_instance_valid(_course):
		return
	_course = Node3D.new()
	_course.name = "TutorialCourse"
	_course.set_script(load(COURSE_SCRIPT))
	var host := map_node if map_node != null else get_parent()
	host.add_child(_course)


func current_prompt() -> String:
	if steps.is_empty() or next_cp >= steps.size():
		return ""
	return Tutorial.prompt(Game, steps[next_cp])


func step_title(i: int) -> String:
	if i < 0 or i >= steps.size():
		return ""
	return String(steps[i].get("title", ""))


# --- de poort: techniek eerst, dan het checkpoint ---------------------------------------------


func _physics_process(delta: float) -> void:
	_sample()
	super._physics_process(delta)
	if finished_run and not free_roam and player != null and is_instance_valid(player) \
			and player.global_position.y < FALL_Y:
		_start_free_roam()


func _start_free_roam() -> void:
	free_roam = true
	player.global_position = FREE_ROAM_DROP
	player.velocity = Vector3.ZERO
	free_roam_started.emit()


## Per tick kijken welke techniek de pawn doet. Alleen de technieken die bij een stap horen tellen,
## zodat een sprint tijdens de wallrun-stap geen wallrun wordt.
func _sample() -> void:
	if player == null or not is_instance_valid(player):
		return
	var tech := _tech_now()
	if tech != "":
		_seen[tech] = true
	# walljump is een teller, geen toestand
	if player.walljumps > _walljumps:
		_seen["walljump"] = true
		_walljumps = player.walljumps
	if player.move_fx == Player.MOVE_DIVE:
		_seen["dive"] = true
	if player.move_fx == Player.MOVE_ROLL:
		_seen["roll"] = true


func _tech_now() -> String:
	if player.is_wallrunning():
		return "wallrun"
	if player.is_surfing():
		# Which ramp (playtest: left and right are two steps). Running down the course (+z) the left
		# ramp is on the +x side and faces -x; the right ramp faces +x.
		var nx: float = (player.get("_surf_normal") as Vector3).x
		if nx < -0.1:
			_seen["surf_left"] = true
		elif nx > 0.1:
			_seen["surf_right"] = true
		return "surf"
	if player.is_grappling():
		return "grapple"
	if player.is_sliding():
		return "slide"
	if SpeedMeter.flat_speed(player.velocity) >= Player.SPRINT_SPEED - 0.6:
		return "sprint"
	return ""


## De techniek van stap `i` gelukt? Meerdere eisen per stap mogen met een "+" in de data.
func step_ok(i: int) -> bool:
	if i <= 0 or i >= steps.size():
		return true
	var tech := Tutorial.tech_of(steps[i])
	for part in tech.split("+", false):
		var key := part.strip_edges()
		if key.is_empty():
			continue
		if not bool(_seen.get(key, false)):
			return false
	return true


func _check_checkpoints() -> void:
	if next_cp >= checkpoints.size():
		return
	if _flat_distance(player.global_position, checkpoints[next_cp]) > Trials.PICK_M:
		return
	if not step_ok(next_cp):
		return # je staat er wel, maar de techniek is nog niet gedaan
	var passed := next_cp
	done[passed] = true
	_seen.clear() # de volgende stap begint met een schone lei
	if next_cp == checkpoints.size() - 1:
		_finish()
		step_passed.emit(passed)
		return
	next_cp += 1
	_last_safe = checkpoints[next_cp - 1]
	step_passed.emit(passed)
	step_changed.emit(next_cp, current_prompt())


## Vallen: terug naar het laatste checkpoint. De baan hangt hoog, dus de grens is niet y = -4.
func _check_fall() -> void:
	if player.global_position.y > FALL_Y:
		_last_safe = player.global_position
		return
	falls += 1
	var back: Vector3 = checkpoints[maxi(0, next_cp - 1)]
	player.global_position = back + Vector3.UP * 1.2
	player.velocity = Vector3.ZERO
	_last_safe = back


func restart() -> void:
	free_roam = false
	super.restart()
	_seen.clear()
	done.clear()
	for i in steps.size():
		done.append(i == 0)
	_walljumps = player.walljumps if player != null else 0
	step_changed.emit(next_cp, current_prompt())


func _finish() -> void:
	super._finish()
	Tutorial.mark_seen()
