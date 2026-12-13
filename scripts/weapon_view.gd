class_name WeaponView
extends RefCounted
## #317: the gun on screen — the kit models, which one shows, where it sits (hip and aim down sights),
## the kit's sounds, the draw, and the ammo panel of the HUD. Split out of `scripts/weapon.gd` as a pure
## move: the bodies are the old Weapon methods with the weapon passed in, the state stays on the weapon
## (`_view_models`, `_view_rest`, `_ads`, `_ads_drop`, `_ads_sight`).


static func hide_blockout(w: Weapon) -> void:
	if w.gun_body:
		w.gun_body.visible = false
	if w.barrel:
		w.barrel.visible = false
	if w.mag:
		w.mag.visible = false


static func setup_models(w: Weapon) -> void:
	for d in Weapon.LOADOUT:
		var id: StringName = d.id
		var ps := Weapon.model_scene(id)
		if ps == null:
			continue
		var inst: Node3D = ps.instantiate() as Node3D
		inst.name = String(id)
		inst.visible = false
		Weapon.no_shadows(inst)
		Weapon.prepare_muzzle(inst)
		w.add_child(inst)
		w._view_models[id] = inst


## Reads every gun's scene and sounds from disk again and rebuilds the models (the weapon lab's L key,
## so an artist sees an edit without restarting).
static func rebuild_models(w: Weapon) -> void:
	for id in w._view_models:
		(w._view_models[id] as Node).queue_free()
	w._view_models.clear()
	for d in Weapon.LOADOUT:
		WeaponKit.reload_scene((d as WeaponDef).id)
	setup_models(w)
	if w.def != null:
		apply_kit_sounds(w)
		apply_for_def(w)


static func apply_for_def(w: Weapon) -> void:
	hide_blockout(w)
	for id in w._view_models:
		(w._view_models[id] as Node3D).visible = false
	if not w._view_models.has(w.def.id):
		return
	var model: Node3D = w._view_models[w.def.id]
	model.visible = true
	var fit := Weapon.fit_model(model, w.def.id, w._rest_pos)
	w.position = fit.root + w.third_person_pull()
	w.muzzle.position = fit.muzzle
	w._view_rest = w.position
	w._ads_drop = -float(fit.sight_y) - Weapon.ADS_SIGHT_GAP if fit.has("sight_y") else -0.092
	# The sight point in the gun's own space (#362), used by ads_pose to put it on the eye line.
	w._ads_sight = Vector3(fit.sight) if fit.has("sight") else null


## The held gun's model is on screen (not scoped, not mid-throw). First-person arms follow this.
static func model_shown(w: Weapon) -> bool:
	if w.def == null or not w._view_models.has(w.def.id):
		return w.visible
	return w.visible and (w._view_models[w.def.id] as Node3D).visible


## Hold RMB on a gun with `ads_fov`: sniper scope (FOV 38, viewmodel hidden) or SMG iron sights
## (FOV 72, gun slides to the centre, tighter spread). Other guns never ADS.
static func update_ads(w: Weapon) -> void:
	var def := w.def
	var want := (
		w._is_local()
		and def != null
		and def.has_ads()
		and w._throw_left <= 0.0
		and w._owner_alive()
		and not w.trigger_locked()
		and not w._owner_sliding()
		and aim_input_allowed()
		and Input.is_action_pressed("zoom")
	)
	w._ads = want
	if w.camera:
		w.camera.ads_fov = def.ads_fov if w._ads else 0.0
	var scope := w._ads and def != null and def.is_scope()
	var hud := w._hud_node()
	# Bots share this function and must not write the local HUD.
	if hud and w._is_local():
		hud.set_sniper_ads(scope)
		# Sniper hip has no crosshair. Scoped, and every other gun, keeps one.
		hud.set_sniper_hip(def != null and def.id == &"sniper" and not scope)
	for id in w._view_models:
		var n: Node3D = w._view_models[id]
		n.visible = (not scope) and w._throw_left <= 0.0 and def != null and id == def.id


## There is no mouse to capture in a headless run (the checks aim with the zoom action alone).
static func aim_input_allowed() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"


static func ads_pose(w: Weapon) -> Vector3:
	# #362: put the sight itself on the eye line instead of nudging the whole gun by its height. The gun
	# moves so the sight point lands in front of the eye, a few millimetres under the crosshair.
	if w._ads_sight == null:
		return Vector3(0.0, w._ads_drop, w._view_rest.z - 0.02)
	var o: Vector3 = w._ads_sight
	return Vector3(-o.x, -o.y - Weapon.ADS_SIGHT_GAP, -Weapon.ADS_SIGHT_Z - o.z)


## #381: the ADS pose for a viewmodel built by fit_model (the replay gun), so the killcam puts the gun
## where the live weapon does. The same numbers as ads_pose().
static func ads_pose_for(fit: Dictionary, rest_pos: Vector3) -> Vector3:
	if fit.has("sight"):
		var o := Vector3(fit.sight)
		return Vector3(-o.x, -o.y - Weapon.ADS_SIGHT_GAP, -Weapon.ADS_SIGHT_Z - o.z)
	var drop := -float(fit.sight_y) - Weapon.ADS_SIGHT_GAP if fit.has("sight_y") else -0.092
	return Vector3(0.0, drop, rest_pos.z - 0.02)


## The kit's reload and dry sounds for this gun, or the weapon scene's own. The fire sound is picked
## per shot (play_fire_sfx), here only the first one for code that reads fire_sfx.stream.
static func apply_kit_sounds(w: Weapon) -> void:
	w.fire_sfx.stream = WeaponKit.fire_sound(w.def)
	if w.far_sfx != null:
		w.far_sfx.stream = WeaponKit.distant_sound(w.def.id)
	w.reload_sfx.stream = WeaponKit.sound(w.def.id, &"reload", w._default_reload_sound)
	w.empty_sfx.stream = WeaponKit.sound(w.def.id, &"dry", w._default_dry_sound)


## Pulling the gun out: the kit's draw sound and draw clip, when it has them.
static func play_draw(w: Weapon) -> void:
	WeaponModel.play_clip(w._current_model(), &"draw")
	var draw := WeaponKit.sound(w.def.id, &"draw")
	if draw == null:
		return
	if w._draw_sfx == null:
		w._draw_sfx = AudioStreamPlayer3D.new()
		w._draw_sfx.name = "DrawSfx"
		w._draw_sfx.bus = w.fire_sfx.bus
		w._draw_sfx.volume_db = -6.0
		w.add_child(w._draw_sfx)
	w._draw_sfx.stream = draw
	w._draw_sfx.play()


static func refresh_hud(w: Weapon) -> void:
	if not w._is_local():
		return
	var hud := w._hud_node()
	if hud:
		var names: PackedStringArray = []
		for d in w.slots:
			names.append(d.display_name)
		hud.set_weapon_slots(names)
		hud.set_weapon_index(w._active_index)
		hud.set_ammo(w.ammo, w.def.mag_size)
		hud.set_reloading(w._reload_left > 0.0)
