class_name ReverbZones
extends Node
## Reverb zones (#547): indoors sounds different from outdoors. Each map lists boxes in AmbienceDefs
## (`zones`: {name, preset, center, size}); while the listener (the camera that renders: player, spectate,
## killcam) is inside one, the game sounds get that room's reverb.
##
## How: the SFX bus (shots, steps, landings, impacts, grenades, knives; the Enemies bus sends into it)
## carries one AudioEffectReverb per preset, dry 1 and wet 0. The zone the listener is in slides its
## preset's wet up and the others down over FADE seconds, so going through a door never clicks; a preset
## at wet 0 is switched off and costs nothing. Listener-side on purpose: it is one bus for every sound and
## needs no per-source routing.
##
## Plain boxes instead of Area3D: an Area3D is a physics object in the match's space (ray queries with
## collide_with_areas could see it); an AABB test on the camera position touches nothing of the match.
## Like MapAmbience it is never built on a dedicated server or a headless run.

const BUS := &"SFX"
## Seconds for a preset to go from dry to its full wet (and back): smooth, no click, no lag you notice.
const FADE := 0.35
## wet = level of the reverb return. Kept low: the dry shot stays in front, the room is around it.
const PRESETS := {
	&"small": {"room_size": 0.32, "damping": 0.6, "spread": 0.8, "hipass": 0.15, "predelay_msec": 12.0,
		"predelay_feedback": 0.2, "wet": 0.22},
	&"large": {"room_size": 0.78, "damping": 0.35, "spread": 1.0, "hipass": 0.1, "predelay_msec": 45.0,
		"predelay_feedback": 0.3, "wet": 0.26},
	# Between tall walls outdoors: one short late echo, hardly a tail.
	&"slap": {"room_size": 0.12, "damping": 0.8, "spread": 0.6, "hipass": 0.25, "predelay_msec": 85.0,
		"predelay_feedback": 0.15, "wet": 0.14},
}
const ORDER: Array[StringName] = [&"small", &"large", &"slap"]

var zones: Array[Dictionary] = []
## Current wet per preset (what the bus effect has now).
var wet := {&"small": 0.0, &"large": 0.0, &"slap": 0.0}
var current: StringName = &""
## Tests set this instead of a camera.
var listener_override := Vector3.INF


## Takes the zones of a map config; bad entries (unknown preset, empty box) are skipped with a warning.
func setup(cfg_zones: Array) -> void:
	zones.clear()
	for z: Dictionary in cfg_zones:
		var preset := StringName(z.get("preset", ""))
		var size: Vector3 = z.get("size", Vector3.ZERO)
		if not PRESETS.has(preset) or size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
			push_warning("reverb zone %s skipped (preset %s, size %s)" % [z.get("name", "?"), preset, size])
			continue
		var c: Vector3 = z.get("center", Vector3.ZERO)
		zones.append({"name": str(z.get("name", "Zone")), "preset": preset, "box": AABB(c - size * 0.5, size)})


func _ready() -> void:
	ensure_effects()


func _exit_tree() -> void:
	# The next map (or the menu) starts dry.
	for p in ORDER:
		wet[p] = 0.0
		_apply(p)


## The reverb effects on the SFX bus, created once (idempotent), each named after its preset.
static func ensure_effects() -> void:
	var idx := AudioServer.get_bus_index(BUS)
	if idx < 0:
		return
	for p in ORDER:
		if effect_index(p) >= 0:
			continue
		var r := AudioEffectReverb.new()
		r.resource_name = "reverb_" + String(p)
		var cfg: Dictionary = PRESETS[p]
		for k in cfg:
			if k != "wet":
				r.set(k, cfg[k])
		r.dry = 1.0
		r.wet = 0.0
		AudioServer.add_bus_effect(idx, r)
		AudioServer.set_bus_effect_enabled(idx, AudioServer.get_bus_effect_count(idx) - 1, false)


static func effect_index(preset: StringName) -> int:
	var idx := AudioServer.get_bus_index(BUS)
	if idx < 0:
		return -1
	for i in AudioServer.get_bus_effect_count(idx):
		var e := AudioServer.get_bus_effect(idx, i)
		if e is AudioEffectReverb and e.resource_name == "reverb_" + String(preset):
			return i
	return -1


## The preset at `pos`: the smallest box that holds it (a stairwell inside a hall is the stairwell), or "".
func preset_at(pos: Vector3) -> StringName:
	var best: StringName = &""
	var best_vol := INF
	for z in zones:
		var box: AABB = z.box
		if box.has_point(pos) and box.get_volume() < best_vol:
			best = z.preset
			best_vol = box.get_volume()
	return best


func _listener() -> Vector3:
	if listener_override != Vector3.INF:
		return listener_override
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam else Vector3.INF


func _process(delta: float) -> void:
	step(delta)


## One fade step towards the preset of the listener's spot (the menu backdrop stays dry).
func step(delta: float) -> void:
	var pos := _listener()
	current = &"" if Game.menu_match or pos == Vector3.INF else preset_at(pos)
	for p in ORDER:
		var full: float = PRESETS[p].wet
		var target := full if p == current else 0.0
		var nxt := move_toward(float(wet[p]), target, full / FADE * delta)
		if nxt != wet[p]:
			wet[p] = nxt
			_apply(p)


func _apply(p: StringName) -> void:
	var i := effect_index(p)
	if i < 0:
		return
	var bus := AudioServer.get_bus_index(BUS)
	var r := AudioServer.get_bus_effect(bus, i) as AudioEffectReverb
	r.wet = float(wet[p])
	var on := float(wet[p]) > 0.0
	if AudioServer.is_bus_effect_enabled(bus, i) != on:
		AudioServer.set_bus_effect_enabled(bus, i, on)
