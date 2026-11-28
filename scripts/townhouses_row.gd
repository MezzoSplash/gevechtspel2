extends Node3D
## Eén rij grachtenpanden langs de oostkade bij de ophaalbrug (#322 v3, slice 1).
##
## Elke rij leest als losse Amsterdamse panden: eigen breedte (5-8 m), hoogte, gevelkleur binnen
## palet A en een eigen geveltop (trap, hals, klok of lijst). De gevel heeft diepte: raamnissen,
## kroonlijsten, stoepjes, kelderdeurtjes en hijsbalken, en de daklijn springt.
##
## Grenzen aan het spel:
## - De panden staan op de kade vanaf x = 11,0 (de buitenrand van de kade-paving), dus de loopvlakken
##   van kade, wallrun en surf blijven waar ze zijn. Wat nieuw is, is massief: elk pand krijgt een
##   StaticBody3D met een box-collider, zodat een kogel raakt wat je ziet.
## - Omdat er collision bij komt, moet NET_VERSION omhoog: beweging is client-authoritative en een
##   oude client zou door de nieuwe gevels heen lopen.
const FACADE_X := 12.4 # vrij van de surf-corridor langs de kade (die loopt op x ~10,6)
const DEPTH := 2.4 # ondieper dan de wallrun-route op x 15,1
const Z_FROM := -14.0
const Z_TO := 11.6 # de wallrun-routes bij z 12,7 en 13,3 blijven vrij
const MIN_W := 5.0
const MAX_W := 8.0
const MIN_H := 9.0
const MAX_H := 13.0
const WIN := Vector2(0.95, 1.55)
const WIN_INSET := 0.08
const FLOOR_H := 3.1
const CORNICE_H := 0.35
const CORNICE_OUT := 0.25
const BEAM_LEN := 1.1
const BEAM_H := 0.18

## Palet A, zonder oranje en zonder fel blauw.
const FACADES := [
	Color(0.42, 0.28, 0.2), # donkerrode baksteen
	Color(0.38, 0.33, 0.3), # bruingrijs
	Color(0.5, 0.44, 0.36), # warm zand
	Color(0.3, 0.35, 0.32), # groengrijs
	Color(0.6, 0.57, 0.52), # gebroken wit pleister
]
const TRIM := Color(0.22, 0.19, 0.16)
const GLASS := Color(0.12, 0.16, 0.22)
const GLASS_LIT := Color(1.0, 0.86, 0.6)
const WOOD := Color(0.24, 0.15, 0.1)
const STONE := Color(0.34, 0.32, 0.29)

var houses := 0
var colliders := 0
var _masses: Array[Transform3D] = []
var _mass_colors: Array[Color] = []
var _trims: Array[Transform3D] = []
var _glass: Array[Transform3D] = []
var _glass_tones: Array[Color] = []
var _doors: Array[Transform3D] = []
var _stoops: Array[Transform3D] = []
var _beams: Array[Transform3D] = []
var _gable_steps: Array[Transform3D] = []
var _gable_colors: Array[Color] = []
var _roofs: Array[Transform3D] = []


func _ready() -> void:
	var z := Z_FROM
	var i := 0
	while z < Z_TO - MIN_W:
		var w := _pick(i * 3 + 1, MIN_W, MAX_W)
		var h := _pick(i * 5 + 2, MIN_H, MAX_H)
		_build_house(z, w, h, i)
		z += w
		i += 1
	_build()
	print("TownhousesRow: %d panden, %d colliders, %d ramen" % [houses, colliders, _glass.size()])


## Deterministisch pseudo-random per index, zodat de rij elke run gelijk is.
func _pick(seed_i: int, lo: float, hi: float) -> float:
	var v := absf(sin(float(seed_i) * 12.9898 + 78.233) * 43758.5453)
	return lo + (hi - lo) * fmod(v, 1.0)


func _build_house(z0: float, w: float, h: float, idx: int) -> void:
	var colour: Color = FACADES[idx % FACADES.size()]
	var cz := z0 + w * 0.5
	var cx := FACADE_X + DEPTH * 0.5
	# Massief blok van de kade tot de goot.
	_masses.append(Transform3D(Basis.from_scale(Vector3(DEPTH, h, w - 0.12)), Vector3(cx, h * 0.5, cz)))
	_mass_colors.append(colour)
	houses += 1
	_add_collider(Vector3(cx, h * 0.5, cz), Vector3(DEPTH, h, w - 0.12))
	# Kroonlijst: een band die iets uitsteekt, en die de daklijn laat verspringen.
	_trims.append(Transform3D(Basis.from_scale(Vector3(DEPTH + CORNICE_OUT, CORNICE_H, w - 0.02)), Vector3(cx + CORNICE_OUT * 0.5, h - CORNICE_H * 0.5, cz)))
	# Zadeldak: twee hellingen met de nok evenwijdig aan de straat. Boven de goot, dus boven de surfrand.
	var slope := 0.55
	var half := DEPTH * 0.5
	var roof_len := half / cos(slope)
	for side in [-1.0, 1.0]:
		var b := Basis(Vector3.BACK, side * slope) * Basis.from_scale(Vector3(roof_len, 0.18, w - 0.15))
		var at := Vector3(FACADE_X + DEPTH * 0.5 + side * half * 0.5, h + half * 0.5 * sin(slope), cz)
		_roofs.append(Transform3D(b, at))
	# Geveltop.
	_gable(idx, z0, w, h, cz, colour)
	# Ramen in een nis: kozijn iets naar binnen, glas erachter.
	var floors := maxi(1, int(floor((h - 1.4) / FLOOR_H)))
	var cols := maxi(1, int(floor((w - 1.2) / 2.4)))
	for f in floors:
		var y := 1.9 + float(f) * FLOOR_H
		if y > h - CORNICE_H - 1.0:
			break
		for c in cols:
			var off := -(float(cols) - 1.0) * 1.2 + float(c) * 2.4
			var at := Vector3(FACADE_X + WIN_INSET, y, cz + off)
			_trims.append(Transform3D(Basis.from_scale(Vector3(0.06, WIN.y * 1.12, WIN.x * 1.14)), at))
			_glass.append(Transform3D(Basis.from_scale(Vector3(0.02, WIN.y, WIN.x)), at - Vector3(WIN_INSET * 0.6, 0, 0)))
			var lit := (idx * 7 + f * 3 + c) % 5 < 2
			_glass_tones.append(GLASS_LIT if lit else GLASS)
	# Deur, stoepje en kelderdeur op de begane grond.
	var dz := cz + (w * 0.5 - 2.2) * (1.0 if idx % 2 == 0 else -1.0)
	_doors.append(Transform3D(Basis.from_scale(Vector3(0.06, 2.15, 1.15)), Vector3(FACADE_X - 0.02, 1.1, dz)))
	_stoops.append(Transform3D(Basis.from_scale(Vector3(0.5, 0.16, 1.5)), Vector3(FACADE_X - 0.25, 0.08, dz)))
	_stoops.append(Transform3D(Basis.from_scale(Vector3(0.35, 0.32, 1.4)), Vector3(FACADE_X - 0.18, 0.16, dz)))
	if w > 6.2:
		# Kelderingang naast de deur: een trapje naar beneden met een luifel.
		_stoops.append(Transform3D(Basis.from_scale(Vector3(0.9, 0.1, 1.2)), Vector3(FACADE_X - 0.55, 0.05, dz - 1.6)))
		_trims.append(Transform3D(Basis.from_scale(Vector3(0.7, 0.08, 1.3)), Vector3(FACADE_X - 0.3, 0.9, dz - 1.6)))
	# Hijsbalk bovenin, aan de gevel.
	_beams.append(Transform3D(Basis.from_scale(Vector3(BEAM_LEN, BEAM_H, BEAM_H)), Vector3(FACADE_X - BEAM_LEN * 0.5, h - 1.1, cz)))


## Vier geveltoppen: trap, hals, klok en lijst. Ze staan boven de goot, dus boven de surfrand.
func _gable(idx: int, z0: float, w: float, h: float, cz: float, colour: Color) -> void:
	var kind := idx % 4
	var top := h
	var width := w - 0.6
	if kind == 0: # trapgevel: vijf treden naar binnen
		for s in 5:
			var frac := 1.0 - float(s) * 0.18
			_gable_steps.append(Transform3D(Basis.from_scale(Vector3(DEPTH * 0.42, 0.5, width * frac)), Vector3(FACADE_X + DEPTH * 0.2, top + 0.25 + float(s) * 0.5, cz)))
	elif kind == 1: # halsgevel: smalle hals met een blok erop
		_gable_steps.append(Transform3D(Basis.from_scale(Vector3(DEPTH * 0.3, 1.4, width * 0.42)), Vector3(FACADE_X + DEPTH * 0.15, top + 0.7, cz)))
		_gable_steps.append(Transform3D(Basis.from_scale(Vector3(DEPTH * 0.34, 0.9, width * 0.7)), Vector3(FACADE_X + DEPTH * 0.17, top + 1.85, cz)))
	elif kind == 2: # klokgevel: een brede boog in drie blokken
		_gable_steps.append(Transform3D(Basis.from_scale(Vector3(DEPTH * 0.36, 0.7, width * 0.9)), Vector3(FACADE_X + DEPTH * 0.18, top + 0.35, cz)))
		_gable_steps.append(Transform3D(Basis.from_scale(Vector3(DEPTH * 0.32, 0.7, width * 0.6)), Vector3(FACADE_X + DEPTH * 0.16, top + 1.05, cz)))
		_gable_steps.append(Transform3D(Basis.from_scale(Vector3(DEPTH * 0.26, 0.6, width * 0.28)), Vector3(FACADE_X + DEPTH * 0.13, top + 1.7, cz)))
	else: # lijstgevel: alleen een extra lijst, geen top
		_gable_steps.append(Transform3D(Basis.from_scale(Vector3(DEPTH + 0.18, 0.22, width + 0.05)), Vector3(FACADE_X + DEPTH * 0.5, top + 0.11, cz)))
	_gable_colors.append(colour)


func _add_collider(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	colliders += 1


func _build() -> void:
	# Massa's in één MultiMesh met per-pand kleur.
	if not _masses.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = BoxMesh.new()
		mm.instance_count = _masses.size()
		for i in _masses.size():
			mm.set_instance_transform(i, _masses[i])
			mm.set_instance_color(i, _mass_colors[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "RowMasses"
		mmi.multimesh = mm
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.9
		mmi.material_override = m
		add_child(mmi)
	if not _gable_steps.is_empty():
		var mmg := MultiMesh.new()
		mmg.transform_format = MultiMesh.TRANSFORM_3D
		mmg.use_colors = true
		mmg.mesh = BoxMesh.new()
		mmg.instance_count = _gable_steps.size()
		for i in _gable_steps.size():
			mmg.set_instance_transform(i, _gable_steps[i])
			mmg.set_instance_color(i, _gable_colors[mini(i, _gable_colors.size() - 1)])
		var mmgi := MultiMeshInstance3D.new()
		mmgi.name = "Gables"
		mmgi.multimesh = mmg
		var gm := StandardMaterial3D.new()
		gm.vertex_color_use_as_albedo = true
		gm.roughness = 0.9
		mmgi.material_override = gm
		add_child(mmgi)
	_add_boxes(_trims, TRIM, "Trims")
	_add_boxes(_doors, WOOD, "Doors")
	_add_boxes(_stoops, STONE, "Stoops")
	_add_boxes(_beams, TRIM, "HoistBeams")
	_add_boxes(_roofs, Color(0.26, 0.32, 0.3), "Roofs")
	if not _glass.is_empty():
		var mmw := _multimesh(_glass, "Windows", true)
		for i in _glass.size():
			mmw.multimesh.set_instance_color(i, _glass_tones[i])
		var wm := StandardMaterial3D.new()
		wm.vertex_color_use_as_albedo = true
		wm.metallic = 0.2
		wm.roughness = 0.25
		mmw.material_override = wm
		add_child(mmw)


func _add_boxes(xforms: Array[Transform3D], col: Color, node_name: String) -> void:
	if xforms.is_empty():
		return
	var mmi := _multimesh(xforms, node_name)
	mmi.multimesh.mesh = BoxMesh.new()
	mmi.material_override = _solid(col, 0.8, 0.05)
	add_child(mmi)


func _multimesh(xforms: Array[Transform3D], node_name: String, with_colors := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.use_colors = with_colors
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	return mmi


func _solid(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m
