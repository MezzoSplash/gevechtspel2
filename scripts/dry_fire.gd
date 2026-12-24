class_name DryFire
extends RefCounted
## #628: what your own gun says about its magazine. A hollow tick under the last few rounds, the bolt or
## slide that stays open after the last one, and one click for every pull of the trigger on an empty gun.
## Only the local player hears these, and they change nothing: rate, reload and ammo stay the gun's own.
##
## Sounds per kind of gun live in assets/sounds/ (tools/gen_hit_sfx.py). A kit's own `dry` file wins.

const FAMILY := {&"pistol": &"pistol", &"revolver": &"revolver", &"rifle": &"rifle", &"smg": &"smg", &"lmg": &"lmg",
	&"sniper": &"sniper", &"shotgun": &"shotgun", &"slug": &"shotgun"}
## A gun that is not in the list goes by how it reloads.
const FAMILY_BY_RELOAD := {&"mag": &"rifle", &"shells": &"shotgun", &"cylinder": &"revolver", &"bolt": &"sniper"}
const LAST := {
	&"pistol": preload("res://assets/sounds/last_pistol.wav"), &"revolver": preload("res://assets/sounds/last_revolver.wav"),
	&"rifle": preload("res://assets/sounds/last_rifle.wav"), &"smg": preload("res://assets/sounds/last_smg.wav"),
	&"lmg": preload("res://assets/sounds/last_lmg.wav"), &"sniper": preload("res://assets/sounds/last_sniper.wav"),
	&"shotgun": preload("res://assets/sounds/last_shotgun.wav"),
}
const DRY := {
	&"pistol": preload("res://assets/sounds/dry_pistol.wav"), &"revolver": preload("res://assets/sounds/dry_revolver.wav"),
	&"rifle": preload("res://assets/sounds/dry_rifle.wav"), &"smg": preload("res://assets/sounds/dry_smg.wav"),
	&"lmg": preload("res://assets/sounds/dry_lmg.wav"), &"sniper": preload("res://assets/sounds/dry_sniper.wav"),
	&"shotgun": preload("res://assets/sounds/dry_shotgun.wav"),
}
const LOW := preload("res://assets/sounds/mag_low.wav")

const LAST_DB := -3.0
const DRY_DB := -4.0
const LOW_DB := -14.0
const LAST_MIN_MAG := 3 # a gun with one or two rounds would do it on every other shot
const LOW_MIN_MAG := 15
const LOW_SEC := 0.3 # s of fire that gets the tick, but always 3 to 6 rounds


static func family(def: WeaponDef) -> StringName:
	if FAMILY.has(def.id):
		return FAMILY[def.id]
	return FAMILY_BY_RELOAD.get(def.reload_style, &"rifle")


static func dry_sound(def: WeaponDef) -> AudioStream:
	return WeaponKit.sound(def.id, &"dry", DRY[family(def)])


static func last_sound(def: WeaponDef) -> AudioStream:
	return LAST[family(def)] if def.mag_size >= LAST_MIN_MAG else null


## How many rounds before the last one get the tick. 0 for a small magazine.
static func low_rounds(def: WeaponDef) -> int:
	return clampi(roundi(def.fire_rate * LOW_SEC), 3, 6) if def.mag_size >= LOW_MIN_MAG else 0


## Every frame the trigger is live, before the gun acts on the input: a round that leaves in this same
## frame is a shot and not a click. Holding the trigger is one pull, so it clicks once at most.
static func on_trigger(w: Weapon) -> void:
	if w.def == null or w.def.melee or w.ammo > 0 or not Input.is_action_just_pressed("fire"):
		return
	if w._melee_left > 0.0 or w._throw_left > 0.0:
		return
	for busy in [&"melee", &"switch_weapon", &"weapon_1", &"weapon_2"]:
		if Input.is_action_just_pressed(busy):
			return
	w.empty_sfx.voice(dry_sound(w.def), DRY_DB, randf_range(0.97, 1.03))


## A round has left the gun: `w.ammo` is what remains.
static func on_shot(w: Weapon) -> void:
	if w.def == null or not w._is_local():
		return
	if w.ammo <= 0:
		w.empty_sfx.voice(last_sound(w.def), LAST_DB)
	elif w.ammo <= low_rounds(w.def):
		# A little higher with every round: it runs out.
		w.empty_sfx.voice(LOW, LOW_DB, 1.0 + 0.05 * float(low_rounds(w.def) - w.ammo))
