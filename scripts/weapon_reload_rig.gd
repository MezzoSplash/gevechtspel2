class_name WeaponReloadRig
extends RefCounted
## #252/#317: the loose parts a reload moves — a magazine, one shell and the LMG's feed cover — and
## the poses that drive them. Split out of `scripts/weapon.gd` as a pure move: the bodies are the old
## Weapon methods, with the weapon passed in. Built in code instead of in the .tscn, so the scene
## keeps carrying only the gun, and they are all no-shadow children of the weapon so the gun's tilt
## carries them. The left hand is not built here: it is the pawn's own first-person CrystalHands,
## which `place_props` pulls to the mag.


static func setup(w: Weapon) -> void:
	var shell := CrystalMesh.shell_material()
	var glow := CrystalMesh.glow_material(Color(0.55, 0.78, 1.0))
	w._reload_mag = prop(w, box(Vector3(0.045, 0.11, 0.07)), glow)
	w._reload_shell = prop(w, box(Vector3(0.028, 0.03, 0.028)), glow)
	w._reload_cover = prop(w, box(Vector3(0.07, 0.012, 0.10)), shell)


static func prop(w: Weapon, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	w.add_child(m)
	return m


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


## Samples the gun's reload style at progress `t` and puts the viewmodel and the props there.
static func apply_pose(w: Weapon, t: float) -> void:
	var s := ReloadAnims.solve(w.def.reload_style, t, w._reload_shells, w.def.reload_cover)
	var own := w._own_reload()
	# A gun with its own reload clip moves itself: the code's tilt, dip and loose parts stay out,
	# only the left hand keeps the style's curve.
	w._reload_rot = Vector3.ZERO if own else s.rot
	w._reload_dip = Vector3.ZERO if own else s.pos
	place_props(w, s, own)


## Puts the loose parts where the style wants them and pulls the first-person left hand off the gun
## toward the mag / port / cylinder. A scoped gun hides its model while aiming, so the props hide with
## it; the hands already follow `model_shown()` themselves.
static func place_props(w: Weapon, s: Dictionary, own_clip := false) -> void:
	w._reload_mag.visible = false
	w._reload_shell.visible = false
	w._reload_cover.visible = false
	var hidden := w._reload_left <= 0.0 or not w.model_shown()
	if not hidden and not own_clip:
		match w.def.reload_style:
			ReloadAnims.SHELLS:
				w._reload_shell.visible = true
				w._reload_shell.position = (s.hand as Vector3) + Vector3(0.0, 0.02, -0.04)
			ReloadAnims.MAG:
				w._reload_mag.visible = true
				w._reload_mag.position = ReloadAnims.MAG_WELL.lerp(ReloadAnims.MAG_DROPPED, float(s.mag))
				w._reload_mag.rotation.z = -0.4 * float(s.mag)
				w._reload_cover.visible = w.def.reload_cover
				w._reload_cover.position = ReloadAnims.COVER_CLOSED.lerp(ReloadAnims.COVER_OPEN, float(s.cover))
				w._reload_cover.rotation.x = -0.9 * float(s.cover)
	var hands := w.view_hands()
	if hands == null:
		return
	if hidden or float(s.hand_w) <= 0.001:
		hands.reach[0] = [Vector3.ZERO, 0.0]
	else:
		hands.reach[0] = [hands.to_local(w.to_global(s.hand)), float(s.hand_w)]
