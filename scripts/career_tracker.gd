class_name CareerTracker
extends Node
## #428: telt de eigen kills, deaths, style en combo's mee in CareerStats, uit signalen die deze machine
## toch al krijgt (geen nieuw netwerkverkeer):
## - Game.kill_feed (elke machine): eigen kill of eigen death, met wapen, trick-labels en slachtoffer;
##   een bot herken je aan zijn scorerij met een negatief peer-id;
## - Game.trick_scored (elke machine, met het id van de killer): de style van een eigen trick-kill;
## - Game.combo_changed (alleen de eigenaar van de combo): een gelande combo.
## Niet in Trials, de style-trial of de tutorial (Game.trials), niet op een dedicated server, en niet in
## een headless run (de checks spelen honderden matches), tenzij `record_headless` aan staat.
## Een nieuw gehaalde uitdaging komt als melding in de HUD. Opslaan gebeurt hooguit om de SAVE_EVERY s
## en aan het eind van een ronde of bij afsluiten.

signal challenge_done(c: Dictionary)

const SAVE_EVERY := 3.0

static var record_headless := false

var stats: Dictionary = {}
var _dirty := false
var _save_t := 0.0


func _ready() -> void:
	name = "CareerTracker"
	add_to_group("career_tracker")
	stats = CareerStats.load_stats()
	Game.kill_feed.connect(_on_kill_feed)
	Game.trick_scored.connect(_on_trick_scored)
	Game.combo_changed.connect(_on_combo)
	Game.round_ended.connect(func(_w: int, _n: String, _s: Dictionary) -> void: flush())


func _exit_tree() -> void:
	flush()


func _process(delta: float) -> void:
	if not _dirty:
		return
	_save_t -= delta
	if _save_t <= 0.0:
		flush()


func flush() -> void:
	if _dirty:
		CareerStats.save_stats(stats)
		_dirty = false


## Het menu leest de stand opnieuw; tussendoor kan een check het bestand vervangen.
func reload() -> void:
	flush()
	stats = CareerStats.load_stats()


func counting() -> bool:
	if Game.trials or Game.is_dedicated:
		return false
	return record_headless or DisplayServer.get_name() != "headless"


func my_peer() -> int:
	return Game.multiplayer.get_unique_id() if Game.is_networked() else 1


func my_name() -> String:
	var row: Variant = Game.scores.get(my_peer())
	if row is Dictionary and (row as Dictionary).has("name"):
		return str(row.name)
	return Game.player_name


## Een naam in de killfeed is een bot als zijn scorerij een negatief peer-id heeft.
func is_bot_name(n: String) -> bool:
	for id in Game.scores.keys():
		if int(id) < 0 and str((Game.scores[id] as Dictionary).get("name", "")) == n:
			return true
	return false


func _on_kill_feed(killer_name: String, victim_name: String, weapon_id: StringName, _kt: int, _vt: int,
		tricks: String) -> void:
	if not counting():
		return
	var me := my_name()
	if victim_name == me:
		CareerStats.record_death(stats)
		_changed()
		return
	if killer_name != me:
		return
	CareerStats.record_kill(stats, String(weapon_id), CareerStats.trick_ids_from_label(tricks),
		is_bot_name(victim_name), String(Game.map_id))
	_changed()


func _on_trick_scored(killer_peer_id: int, _tricks: String, points: int, _mult: float, _total: int) -> void:
	if not counting() or killer_peer_id != my_peer():
		return
	CareerStats.record_style(stats, points)
	_changed()


func _on_combo(_points: int, _mult: float, _t: float, _label: String, state: String, banked: int) -> void:
	if not counting() or state != "landed" or banked <= 0:
		return
	CareerStats.record_combo(stats, banked)
	_changed()


func _changed() -> void:
	if not _dirty:
		_save_t = SAVE_EVERY
	_dirty = true
	for c in CareerStats.take_new_done(stats):
		challenge_done.emit(c)
		var hud := get_tree().get_first_node_in_group("hud")
		if hud and hud.has_method("show_notice"):
			hud.show_notice(tr("CHALLENGE DONE  ·  %s") % tr(str(c.text)), 3.5)
