class_name WeaponSlots
extends RefCounted
## #317: which guns a pawn carries and what is left in each — the class slots, switching, the ammo of
## the guns that are not in hand, a refill, and the armory lookups. Split out of `scripts/weapon.gd` as
## a pure move: the bodies are the old Weapon methods with the weapon passed in, the state stays on the
## weapon (`slots`, `_weapon_state`, `_active_index`).


static func cycle(w: Weapon) -> void:
	if not w._owner_alive():
		return
	if w.slots.size() > 1:
		equip(w, (w._active_index + 1) % w.slots.size())


static func has_weapon(w: Weapon, id: StringName) -> bool:
	for d in w.slots:
		if d.id == id:
			return true
	return false


## Class change / spawn: carry only these guns and hold the first one. Unknown ids are skipped.
static func set_slots(w: Weapon, ids: Array) -> void:
	var out: Array[WeaponDef] = []
	for id in ids:
		var d := def_for_id(StringName(id))
		if d and not out.has(d):
			out.append(d)
	if out.is_empty():
		out = Weapon.LOADOUT.duplicate()
	w.slots = out
	w._cancel_reload()
	w._melee_left = 0.0
	equip_def(w, w.slots[0], false)


## Remote copy of someone else's gun (Game.sync_weapon). No HUD, no ammo bookkeeping that matters.
## Remote copies do not know the class, so this goes by id and ignores `slots`.
static func equip_remote(w: Weapon, id: StringName) -> void:
	var d := def_for_id(id)
	if d == null or (w.def != null and d.id == w.def.id):
		return
	equip_def(w, d, false)
	# #252: a switch ends a reload, and the stop message is unreliable: do not keep a hand on the mag of
	# the gun this pawn no longer holds.
	w._remote_reload_t = 0.0
	w.drawn_ms = Time.get_ticks_msec() # the server's view of a client's real switch (QUICKDRAW)


## Number keys / Q. Out of range (key 3 with two guns) does nothing.
static func equip(w: Weapon, index: int, save_current: bool = true) -> void:
	if index < 0 or index >= w.slots.size():
		return
	equip_def(w, w.slots[index], save_current)


## Switching stores ammo of the old gun and loads the new one. Reload leftover is dropped.
static func equip_def(w: Weapon, weapon_def: WeaponDef, save_current: bool = true) -> void:
	if weapon_def == null:
		weapon_def = w.slots[0] if not w.slots.is_empty() else Weapon.LOADOUT[0]
	if save_current and w.def != null and weapon_def.id == w.def.id:
		return
	if save_current and w.def != null:
		w._cancel_reload()
		save_state(w)
	w._active_index = maxi(w.slots.find(weapon_def), 0)
	w.def = weapon_def
	w._click_left = 0.0
	var state := load_state(w, w.def.id)
	w.ammo = int(state.ammo)
	w._reload_left = 0.0
	w._reset_reload_pose()
	WeaponView.apply_kit_sounds(w)
	WeaponView.apply_for_def(w)
	if save_current:
		WeaponView.play_draw(w)
	WeaponView.refresh_hud(w)
	w.drawn_ms = Time.get_ticks_msec() if save_current else -100000
	w._ads_k = 0.0
	if save_current and w._is_local():
		Game.announce_weapon(w.owner as Player, w.def.id)


static func cancel_reload(w: Weapon) -> void:
	var was := w._reload_left > 0.0
	w._reload_left = 0.0
	w._reset_reload_pose()
	if was:
		WeaponModel.stop_clip(w._current_model(), &"reload")
	if was:
		# #252: a reload that ends early has to end on every client too, otherwise the body keeps the
		# hand at the mag after a weapon switch, a melee or a throw.
		Game.notify_reload(w.owner as Player, w.reload_wire_index(), 0.0)
	if w.reload_sfx and w.reload_sfx.playing:
		w.reload_sfx.stop()
	var hud := w._hud_node()
	if hud:
		hud.set_reloading(false)


static func save_state(w: Weapon) -> void:
	if w.def == null:
		return
	w._weapon_state[w.def.id] = {"ammo": w.ammo, "reload_left": w._reload_left}


static func load_state(w: Weapon, id: StringName) -> Dictionary:
	if not w._weapon_state.has(id):
		var weapon_def := def_for_id(id)
		w._weapon_state[id] = {
			"ammo": weapon_def.mag_size if weapon_def else 0,
			"reload_left": 0.0,
		}
	return w._weapon_state[id]


static func refill(w: Weapon) -> void:
	for weapon_def in w.slots:
		w._weapon_state[weapon_def.id] = {
			"ammo": weapon_def.mag_size,
			"reload_left": 0.0,
		}
		w._new_mag(weapon_def.id)
	w.ammo = w.def.mag_size
	if w._reload_left > 0.0:
		# #252: a fresh magazine ends the reload here, and everyone else has to hear it too.
		w._reload_left = 0.0
		Game.notify_reload(w.owner as Player, w.reload_wire_index(), 0.0)
	w._reset_reload_pose()
	WeaponView.refresh_hud(w)


static func def_for_id(id: StringName) -> WeaponDef:
	for weapon_def in Weapon.LOADOUT:
		if weapon_def.id == id:
			return weapon_def
	return null


## Index in `LOADOUT`, or -1 when it is not there. Callers that index `LOADOUT` clamp it themselves
## (`armory_index`); the reload wire keeps the -1, because it means something there.
static func armory_index(weapon_def: WeaponDef) -> int:
	if weapon_def == null:
		return -1
	for i in Weapon.LOADOUT.size():
		if Weapon.LOADOUT[i].id == weapon_def.id:
			return i
	return -1
