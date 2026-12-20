extends Node
## #528: a shot moves the gun node, not just the camera. Every gun (the shank has no shot) pushes back
## and its muzzle rises, heavier guns rise more (the rise follows the camera kick), aim-down-sights
## rises less, a held trigger stays capped, and the gun settles back to rest. The model is untouched:
## all of it is on the Weapon node.
##   godot --headless --path . res://tools/check_view_kick.tscn   → "VIEW KICK CHECK OK"
var fails := 0
const DT := 1.0 / 60.0


func _ok(c: bool, msg: String) -> void:
	print("  %s %s" % ["PASS" if c else "FAIL", msg])
	if not c:
		fails += 1


func _ready() -> void:
	var p := (load("res://scenes/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = 1
	p.position = Vector3(0, 3, 0)
	add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	var w := p.weapon
	w.set_process(false)
	await get_tree().process_frame
	var rise := {}
	for d in Weapon.LOADOUT:
		if d.id == &"shank":
			continue
		rise[d.id] = await _one_shot(w, d, false)
		_ok(rise[d.id] > deg_to_rad(0.8), "%s: the muzzle rises %.2f deg on a shot" % [d.id, rad_to_deg(rise[d.id])])
	if rise.has(&"smg") and rise.has(&"revolver") and rise.has(&"sniper"):
		_ok(rise[&"revolver"] > rise[&"smg"] * 2.0 and rise[&"sniper"] > rise[&"smg"] * 2.0,
			"revolver and sniper climb well over the SMG")
	var hip: float = rise.get(&"rifle", 0.0)
	var ads := await _one_shot(w, Weapon.LOADOUT.filter(func(x): return x.id == &"rifle")[0], true)
	_ok(ads > 0.0 and ads < hip * 0.6, "rifle in ADS rises less (%.2f vs %.2f deg)" % [rad_to_deg(ads), rad_to_deg(hip)])
	# A held LMG trigger: ten shots in a row stay under the cap, and half a second later it is at rest.
	var lmg: WeaponDef = Weapon.LOADOUT.filter(func(x): return x.id == &"lmg")[0]
	_settle(w, 1.0)
	var peak := 0.0
	for i in 10:
		w.ammo = maxi(w.ammo, 5)
		w._fire()
		for f in 4:
			w._process(DT)
		peak = maxf(peak, w.rotation.x)
	_ok(peak <= deg_to_rad(9.5), "a held LMG stays under 9.5 deg (peak %.2f)" % rad_to_deg(peak))
	_settle(w, 0.5)
	_ok(absf(w.rotation.x) < deg_to_rad(0.2), "the gun settles back (%.3f deg)" % rad_to_deg(w.rotation.x))
	print("VIEW KICK CHECK %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)


func _settle(w: Weapon, secs: float) -> void:
	for i in int(secs / DT):
		w._process(DT)


## The highest muzzle rise over the frames after one shot, from rest.
func _one_shot(w: Weapon, d: WeaponDef, aimed: bool) -> float:
	WeaponSlots.equip_def(w, d, false)
	await get_tree().process_frame
	_settle(w, 1.5) # draw and ADS blend done, kick at rest
	var before := w.rotation.x
	if aimed:
		w._ads_k = 1.0 # update_ads reads the real mouse button; set the blend the shot reads directly
	w.ammo = maxi(w.ammo, 1)
	w._cooldown = 0.0
	w._fire()
	var top := 0.0
	for i in 6:
		w._process(DT)
		top = maxf(top, w.rotation.x - before)
	return top
