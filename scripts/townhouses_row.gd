extends Node3D
## Eén rij grachtenpanden langs de oostkade bij de ophaalbrug (#322 v3, slice 1).
##
## Elke rij leest als losse Amsterdamse panden: eigen breedte (5-8 m), hoogte, gevelkleur binnen
## palet A en een eigen geveltop (trap, hals, klok of lijst). De gevel heeft diepte: raamnissen met
## witte kozijnen, kroonlijsten, stoepjes, kelderdeurtjes en hijsbalken, en de daklijn springt.
## De gevels dragen de gedeelde baksteentextuur via de textuurlaag van world_paint (tex/tex_scale,
## met mipmaps en anisotropisch filteren), zodat het steen leest en niet als karton.
##
## Grenzen aan het spel:
## - De panden staan op de kade vanaf x = 12,4, dus de loopvlakken van kade, wallrun en surf blijven
##   waar ze zijn. De rij is 2,4 m diep (tot x 14,8) en houdt op bij z 11,6: de wallrun-routes op
##   x 15,1 en bij z 12,7/13,3 blijven zo vrij (check_bot_routes 60/60).
## - Wat nieuw is, is massief: elk pand krijgt een StaticBody3D met een box-collider, zodat een kogel
##   raakt wat je ziet.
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
const FLOOR_H := 3.1
const WIN_W := 0.95
const WIN_H := 1.7
const WIN_DEEP := 0.09 # de raamnis: binnen de 10 cm die niemand voelt
const FRAME_X := FACADE_X - 0.05 # kozijn 5 cm vóór het gevelvlak
const GLASS_X := FACADE_X - 0.02 # glas achter de kozijnvoorkant en vóór de muur
const CORNICE_H := 0.35
const CORNICE_OUT := 0.25
const BEAM_LEN := 1.1
const BEAM_H := 0.18
const BRICK_TEX := "res://assets/maps/townhouses/brick.png"
const TEX_SCALE := 1.7 # meter per tegel
const TEX_MIX := 0.75

## Palet A: warm, met per pand duidelijk verschil. Geen oranje, geen fel blauw (teamkleuren).
const FACADES := [
	Color(0.52, 0.26, 0.18), # baksteenrood
	Color(0.38, 0.2, 0.15), # donkerrood
	Color(0.6, 0.45, 0.24), # oker
	Color(0.19, 0.25, 0.21), # zwartgroen
	Color(0.44, 0.31, 0.23), # warm bruin
	Color(0.74, 0.7, 0.62), # gepleisterd, gebroken wit
]
const TRIM := Color(0.13, 0.11, 0.09)
const FRAME := Color(0.86, 0.84, 0.78) # witte kozijnen en geveltoppen
const GLASS := Color(0.16, 0.22, 0.31) # donkerblauw glas, licht genoeg om in de schaduw te lezen
const GLASS_LIT := Color(1.0, 0.78, 0.46) # warm verlicht raam
const WOOD := Color(0.22, 0.13, 0.09)
const STONE := Color(0.32, 0.3, 0.27)
const ROOF := Color(0.24, 0.29, 0.27)

var houses := 0
var colliders := 0
var windows := 0
var lit_windows := 0
var _brick: Texture2D = null
var _trims: Array[Transform3D] = []
var _frames: Array[Transform3D] = []
var _glass: Array[Transform3D] = []
var _glass_tones: Array[Color] = []
var _doors: Array[Transform3D] = []
var _stoops: Array[Transform3D] = []
var _beams: Array[Transform3D] = []
var _roofs: Array[Transform3D] = []
var _gables: Array[Transform3D] = [] # witte afdekkingen op de geveltoppen
var _gables_by_colour := {} # kleur -> Array[Transform3D]: de topgevel zelf, in de gevelkleur


func _ready() -> void:
	_brick = load(BRICK_TEX)
	var per_colour := {} # kleur -> Array[Transform3D]
	var z := Z_FROM
	var i := 0
	while z < Z_TO - MIN_W:
		var w := _pick(i * 3 + 1, MIN_W, MAX_W)
		var h := _pick(i * 5 + 2, MIN_H, MAX_H)
		var colour: Color = FACADES[i % FACADES.size()]
		if not per_colour.has(colour):
			per_colour[colour] = [] as Array
		(per_colour[colour] as Array).append(
			Vector4(z, w, h, float(i)))
		z += w
		i += 1
	for colour in per_colour.keys():
		for entry in per_colour[colour]:
			_house(entry.x, entry.y, entry.z, int(entry.w), colour)
	_build(per_colour)
	print("TownhousesRow: %d panden, %d colliders, %d ramen (%d verlicht)" % [houses, colliders, windows, lit_windows])


## Deterministisch pseudo-random per index, zodat de rij elke run gelijk is.
func _pick(seed_i: int, lo: float, hi: float) -> float:
	var v := absf(sin(float(seed_i) * 12.9898 + 78.233) * 43758.5453)
	return lo + (hi - lo) * fmod(v, 1.0)


func _house(z0: float, w: float, h: float, idx: int, colour: Color) -> void:
	var cz := z0 + w * 0.5
	var cx := FACADE_X + DEPTH * 0.5
	# Massief blok van de kade tot de goot.
	houses += 1
	_add_collider(Vector3(cx, h * 0.5, cz), Vector3(DEPTH, h, w - 0.14))
	# Kroonlijst: een band die iets uitsteekt, en die de daklijn laat verspringen.
	_trims.append(Transform3D(Basis.from_scale(Vector3(DEPTH + CORNICE_OUT, CORNICE_H, w - 0.02)), Vector3(cx + CORNICE_OUT * 0.5, h - CORNICE_H * 0.5, cz)))
	# Zadeldak: twee hellingen met de nok evenwijdig aan de straat. Boven de goot, dus boven de surfrand.
	var slope := 0.55
	var half := DEPTH * 0.5
	var roof_len := half / cos(slope)
	for side in [-1.0, 1.0]:
		var b := Basis(Vector3.BACK, side * slope) * Basis.from_scale(Vector3(roof_len, 0.18, w - 0.15))
		_roofs.append(Transform3D(b, Vector3(FACADE_X + DEPTH * 0.5 + side * half * 0.5, h + half * 0.5 * sin(slope), cz)))
	_gable(idx, w, h, cz, colour)
	# Ramen: hoog en smal, 3-4 per verdieping, met wit kozijn en de nis eromheen.
	var floors := maxi(1, int(floor((h - 1.9) / FLOOR_H)))
	var cols := clampi(int(round((w - 1.0) / 1.75)), 3, 4)
	var step := (w - 1.1) / float(cols)
	for f in floors:
		var y := 1.85 + float(f) * FLOOR_H
		if y + WIN_H * 0.5 > h - CORNICE_H - 0.35:
			break
		for c in cols:
			var wz := cz - (w - 1.1) * 0.5 + step * (float(c) + 0.5)
			var fx := FRAME_X
			var half_w := WIN_W * 0.5
			var half_h := WIN_H * 0.5
			# Kozijn: vier latten plus een middenstijl en een tussenlat (tweeruits).
			_frames.append(Transform3D(Basis.from_scale(Vector3(0.12, 0.16, WIN_W + 0.26)), Vector3(fx, y + half_h + 0.05, wz)))
			_frames.append(Transform3D(Basis.from_scale(Vector3(0.12, 0.16, WIN_W + 0.26)), Vector3(fx, y - half_h - 0.05, wz)))
			_frames.append(Transform3D(Basis.from_scale(Vector3(0.12, WIN_H + 0.26, 0.16)), Vector3(fx, y, wz - half_w - 0.06)))
			_frames.append(Transform3D(Basis.from_scale(Vector3(0.12, WIN_H + 0.26, 0.16)), Vector3(fx, y, wz + half_w + 0.06)))
			_frames.append(Transform3D(Basis.from_scale(Vector3(0.12, WIN_H, 0.09)), Vector3(fx, y, wz)))
			_frames.append(Transform3D(Basis.from_scale(Vector3(0.10, 0.08, WIN_W)), Vector3(fx - 0.01, y + 0.12, wz)))
			# Glas iets achter het kozijn, dus de nis leest.
			_glass.append(Transform3D(Basis.from_scale(Vector3(0.025, WIN_H, WIN_W)), Vector3(GLASS_X, y, wz)))
			var lit := (idx * 5 + f * 3 + c) % 6 < 2
			_glass_tones.append(GLASS_LIT if lit else GLASS)
			windows += 1
			if lit:
				lit_windows += 1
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
func _gable(idx: int, w: float, h: float, cz: float, colour: Color) -> void:
	var kind := idx % 4
	var top := h
	var width := w - 0.6
	if not _gables_by_colour.has(colour):
		_gables_by_colour[colour] = [] as Array
	var own: Array = _gables_by_colour[colour]
	var depth := DEPTH * 0.9
	if kind == 0: # trapgevel: vijf treden naar binnen, elk met een witte afdekking
		for s in 5:
			var frac := 1.0 - float(s) * 0.18
			var y := top + 0.28 + float(s) * 0.55
			own.append(Transform3D(Basis.from_scale(Vector3(depth, 0.55, width * frac)), Vector3(FACADE_X + depth * 0.5, y, cz)))
			_gables.append(Transform3D(Basis.from_scale(Vector3(depth + 0.04, 0.09, width * frac + 0.04)), Vector3(FACADE_X + depth * 0.5, y + 0.32, cz)))
	elif kind == 1: # halsgevel: smalle hals met een blok erop
		own.append(Transform3D(Basis.from_scale(Vector3(depth, 1.5, width * 0.42)), Vector3(FACADE_X + depth * 0.5, top + 0.75, cz)))
		own.append(Transform3D(Basis.from_scale(Vector3(depth, 0.95, width * 0.7)), Vector3(FACADE_X + depth * 0.5, top + 1.95, cz)))
		_gables.append(Transform3D(Basis.from_scale(Vector3(depth + 0.04, 0.10, width * 0.7 + 0.04)), Vector3(FACADE_X + depth * 0.5, top + 2.47, cz)))
	elif kind == 2: # klokgevel: een brede boog in drie blokken
		own.append(Transform3D(Basis.from_scale(Vector3(depth, 0.75, width * 0.9)), Vector3(FACADE_X + depth * 0.5, top + 0.37, cz)))
		own.append(Transform3D(Basis.from_scale(Vector3(depth, 0.75, width * 0.6)), Vector3(FACADE_X + depth * 0.5, top + 1.12, cz)))
		own.append(Transform3D(Basis.from_scale(Vector3(depth, 0.65, width * 0.28)), Vector3(FACADE_X + depth * 0.5, top + 1.82, cz)))
		_gables.append(Transform3D(Basis.from_scale(Vector3(depth + 0.04, 0.10, width * 0.28 + 0.04)), Vector3(FACADE_X + depth * 0.5, top + 2.19, cz)))
	else: # lijstgevel: alleen een extra lijst, geen top
		own.append(Transform3D(Basis.from_scale(Vector3(DEPTH + 0.18, 0.26, width + 0.05)), Vector3(FACADE_X + DEPTH * 0.5, top + 0.13, cz)))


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


func _build(per_colour: Dictionary) -> void:
	# De massa's per gevelkleur: de shaderlaag tint het baksteenbeeld van world_paint.
	for colour in per_colour.keys():
		var xforms: Array[Transform3D] = []
		for entry in per_colour[colour]:
			var z0: float = entry.x
			var w: float = entry.y
			var h: float = entry.z
			xforms.append(Transform3D(Basis.from_scale(Vector3(DEPTH, h, w - 0.14)), Vector3(FACADE_X + DEPTH * 0.5, h * 0.5, z0 + w * 0.5)))
		var mmi := _multimesh(xforms, "Row_%s" % (colour as Color).to_html(false))
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/world_paint.gdshader")
		mat.set_shader_parameter("albedo", colour)
		if _brick != null:
			mat.set_shader_parameter("tex", _brick)
			mat.set_shader_parameter("tex_scale", TEX_SCALE)
			mat.set_shader_parameter("tex_mix", TEX_MIX)
		mmi.material_override = mat
		add_child(mmi)
	_add_boxes(_trims, TRIM, "Trims", 0.65)
	_add_boxes(_frames, FRAME, "WindowFrames", 0.55)
	_add_boxes(_doors, WOOD, "Doors", 0.6)
	_add_boxes(_stoops, STONE, "Stoops", 0.75)
	_add_boxes(_beams, TRIM, "HoistBeams", 0.65)
	_add_boxes(_roofs, ROOF, "Roofs", 0.8)
	for colour in _gables_by_colour.keys():
		var gx: Array[Transform3D] = []
		for t in _gables_by_colour[colour]:
			gx.append(t)
		if gx.is_empty():
			continue
		var gmm := _multimesh(gx, "Gable_%s" % (colour as Color).to_html(false))
		var gmat := ShaderMaterial.new()
		gmat.shader = load("res://shaders/world_paint.gdshader")
		gmat.set_shader_parameter("albedo", colour)
		if _brick != null:
			gmat.set_shader_parameter("tex", _brick)
			gmat.set_shader_parameter("tex_scale", TEX_SCALE)
			gmat.set_shader_parameter("tex_mix", TEX_MIX)
		gmm.material_override = gmat
		add_child(gmm)
	_add_boxes(_gables, FRAME, "GableCaps", 0.6)
	# Glas: donkerblauw met een lichte reflectie, een paar ramen warm verlicht.
	if not _glass.is_empty():
		var mmg := _multimesh(_glass, "Windows", true)
		for i in _glass.size():
			mmg.multimesh.set_instance_color(i, _glass_tones[i])
		var gm := StandardMaterial3D.new()
		gm.vertex_color_use_as_albedo = true
		gm.metallic = 0.35
		gm.roughness = 0.22
		mmg.material_override = gm
		add_child(mmg)


func _add_boxes(xforms: Array[Transform3D], col: Color, node_name: String, rough: float) -> void:
	if xforms.is_empty():
		return
	var mmi := _multimesh(xforms, node_name)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	mmi.material_override = m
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
