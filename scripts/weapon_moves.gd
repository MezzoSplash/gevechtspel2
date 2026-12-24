class_name WeaponMoves
extends RefCounted
## #317: the two hand moves that are not shooting — the melee bash / shank thrust (V) and the throwing
## knife (F) — as the viewmodel plays them. Split out of `scripts/weapon.gd` as a pure move: the bodies
## are the old Weapon methods with the weapon passed in, the timers stay on the weapon. The server
## decides the hit (`Game.melee`) and spawns the real knife; this is only the animation and the sound.


static func make_player(w: Weapon, stream: AudioStream, db: float) -> AudioStreamPlayer3D:
	var s := AudioStreamPlayer3D.new()
	s.stream = stream
	s.volume_db = db
	s.bus = "SFX"
	s.unit_size = 6.0
	s.max_distance = 40.0
	s.max_polyphony = 2
	w.add_child(s)
	return s


## Thrust animation + swing sound. Cancels a reload and blocks firing until the gun is back.
static func play_melee(w: Weapon) -> void:
	w._melee_cd = Melee.COOLDOWN
	w._melee_left = Weapon.MELEE_ANIM
	var p := w.owner as Player
	if w._is_local() or p.is_bot:
		if w._reload_left > 0.0:
			if w._is_local():
				w._cancel_reload()
			else:
				w._reload_left = 0.0
			WeaponSlots.save_state(w)
		w._cooldown = maxf(w._cooldown, Weapon.MELEE_ANIM * 0.85)
		w.rotation = Vector3.ZERO
	if w._melee_swing_sfx:
		w._melee_swing_sfx.pitch_scale = randf_range(0.93, 1.07)
		w._melee_swing_sfx.play()
	if w._is_local() and w.camera:
		w.camera.add_shake(-1.2, randf_range(-0.6, 0.6), -4.0)


static func play_melee_hit(w: Weapon) -> void:
	if w._melee_hit_sfx:
		var blade := w.def != null and w.def.melee
		w._melee_hit_sfx.stream = HitSounds.next_of(HitSounds.BLADE_HITS if blade else HitSounds.BUTT_HITS, w._melee_hit_sfx.stream)
		w._melee_hit_sfx.pitch_scale = randf_range(0.94, 1.06)
		w._melee_hit_sfx.play()


## 0 → 1 fast (stab out), short hold, then ease back to 0.
static func melee_amount(w: Weapon) -> float:
	var t := 1.0 - w._melee_left / Weapon.MELEE_ANIM
	if t < 0.3:
		return sin(t / 0.3 * PI * 0.5)
	if t < 0.45:
		return 1.0
	return 1.0 - smoothstep(0.45, 1.0, t)


## Short bash: the gun swings sideways toward the centre and forward, so its side leads.
## Local view and remote pawns alike.
static func tick_melee_pose(w: Weapon, delta: float, base: Vector3) -> void:
	if w._melee_left <= 0.0:
		return
	w._melee_left = maxf(w._melee_left - delta, 0.0)
	var k := melee_amount(w) if w._melee_left > 0.0 else 0.0
	if w.def != null and w.def.melee:
		# A thrust, not the gun-butt. The blade leads.
		w.position = w._view_rest + base + Vector3(0.02, 0.03, -0.28) * k
		w.rotation = Vector3(0.2, 0.05, -0.15) * k
		return
	w.position = w._view_rest + base + Vector3(-0.13, 0.05, -0.12) * k
	w.rotation = Vector3(-0.1, 0.75, 0.4) * k


## Throwing knife (F): the knife shows in the right hand for a quick overhand flick, the gun dips out.
## Local view only; the server spawns the real projectile.
static func play_throw(w: Weapon) -> void:
	if w._knife_view == null:
		w._knife_view = Node3D.new() # pivot; fit_model owns the model's own transform
		w._knife_view.name = "KnifeView"
		var model := Weapon.knife_scene().instantiate() as Node3D
		Weapon.no_shadows(model)
		w._knife_view.add_child(model)
		w.get_parent().add_child(w._knife_view)
		var fit := Weapon.fit_model(model, &"knife", w._rest_pos)
		w._knife_root = fit.root
	if w._reload_left > 0.0:
		w._cancel_reload()
		WeaponSlots.save_state(w)
	w._throw_left = Weapon.THROW_ANIM
	w._cooldown = maxf(w._cooldown, Weapon.THROW_ANIM * 0.8)
	tick_throw_pose(w, 0.0)


static func tick_throw_pose(w: Weapon, delta: float) -> void:
	if w._knife_view == null:
		return
	if w._throw_left <= 0.0:
		w._knife_view.visible = false
		return
	w._throw_left = maxf(w._throw_left - delta, 0.0)
	var t := 1.0 - w._throw_left / Weapon.THROW_ANIM
	# 0-0.45: raise behind the shoulder; 0.45-0.6: snap forward; then the hand is empty.
	var wind := smoothstep(0.0, 0.45, t)
	var snap := smoothstep(0.45, 0.6, t)
	w._knife_view.visible = w._throw_left > 0.0 and t < 0.62
	w._knife_view.position = w._knife_root + Vector3(0.02, 0.08 * wind - 0.02 * snap, 0.10 * wind - 0.30 * snap)
	w._knife_view.rotation = Vector3(0.9 * wind - 1.5 * snap, 0.0, -0.25 * wind)
	for id in w._view_models:
		(w._view_models[id] as Node3D).visible = w.def != null and id == w.def.id and w._throw_left <= 0.0
	if w._throw_left <= 0.0:
		WeaponView.apply_for_def(w)
