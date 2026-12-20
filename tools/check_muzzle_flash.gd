extends Node
## #528 point 5: the muzzle flash says what kind of gun fired. Heavy single shots (sniper, revolver, slug)
## flash brighter, longer and further than the rifle, the SMG flash is the shortest, and the muzzle light
## fades out over flash_time instead of switching off in one frame.
##   godot --headless --path . res://tools/check_muzzle_flash.tscn
var fails := 0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _def(id: StringName) -> WeaponDef:
	return Game.weapon_def(id)


func _ready() -> void:
	# 1) Data: the heavy rounds stand out, the SMG is the quickest.
	var rifle := _def(&"rifle")
	for id in [&"sniper", &"revolver", &"slug"]:
		var d := _def(id)
		_ok(d.flash_time > rifle.flash_time and d.flash_energy > rifle.flash_energy and d.flash_range > rifle.flash_range,
			"%s flashes longer, brighter and further than the rifle" % id)
	var shortest := INF
	for d in Weapon.LOADOUT:
		if not (d as WeaponDef).melee:
			shortest = minf(shortest, (d as WeaponDef).flash_time)
	_ok(is_equal_approx(_def(&"smg").flash_time, shortest) and _def(&"smg").flash_time < rifle.flash_time, "the SMG flash is the shortest")
	var looks := {}
	for d in Weapon.LOADOUT:
		var w := d as WeaponDef
		if not w.melee:
			looks["%.3f/%.1f" % [w.flash_time, w.flash_energy]] = true
	_ok(looks.size() >= 5, "at least five different flashes (%d)" % looks.size())

	# 2) The fade: full at the shot, half way at half time, nothing at the end.
	var s := _def(&"sniper")
	_ok(is_equal_approx(Weapon.flash_light_energy(s, s.flash_time), s.flash_energy), "full energy at the shot")
	_ok(is_equal_approx(Weapon.flash_light_energy(s, s.flash_time * 0.5), s.flash_energy * 0.5), "half energy half way")
	_ok(Weapon.flash_light_energy(s, 0.0) == 0.0 and Weapon.flash_light_energy(null, 1.0) == 0.0, "zero at the end and without a gun")

	# 3) On a real pawn: a sniper shot sets the light's energy and range, it fades and then goes off.
	Game.is_offline = true
	var pawn := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	pawn.peer_id = -1
	pawn.is_bot = false
	pawn.set_physics_process(false)
	add_child(pawn)
	for i in 3:
		await get_tree().physics_frame
	var w := pawn.weapon
	w.def = s
	w.slots = [s]
	w._active_index = 0
	w.ammo = s.mag_size
	w._cooldown = 0.0
	w._fire()
	var light := w.muzzle_light
	_ok(light.visible and is_equal_approx(light.light_energy, s.flash_energy) and is_equal_approx(light.omni_range, s.flash_range),
		"a sniper shot lights %.1f at %.1f m (got %.1f at %.1f m)" % [s.flash_energy, s.flash_range, light.light_energy, light.omni_range])
	w._process(s.flash_time * 0.5)
	_ok(light.visible and light.light_energy < s.flash_energy * 0.6 and light.light_energy > 0.0, "half way it has faded (%.2f)" % light.light_energy)
	w._process(s.flash_time)
	_ok(not light.visible, "after flash_time the light is off")

	print("MUZZLE FLASH CHECK %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	get_tree().quit(1 if fails > 0 else 0)
