extends Node3D
## Eén rij grachtenpanden langs de oostkade bij de ophaalbrug (#322 v3, slice 1).
##
## Elke rij leest als losse Amsterdamse panden: eigen breedte (5-8 m), hoogte, gevelkleur binnen
## palet A en een eigen geveltop (trap, hals, klok of lijst). De gevel heeft diepte: raamnissen met
## witte kozijnen, kroonlijsten, stoepjes, kelderdeurtjes en hijsbalken, en de daklijn springt.
##
## Alles zit in drie MultiMeshes: steen (gevels én topgevels, per instance van kleur en met de
## baksteentextuur via shaders/brick_paint), glas en schrijnwerk. Drie draw calls voor de hele rij.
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
const FRAME_X := FACADE_X - 0.05 # kozijn 5 cm vóór het gevelvlak
const GLASS_X := FACADE_X - 0.02 # glas achter de kozijnvoorkant en vóór de muur
const CORNICE_H := 0.35
const CORNICE_OUT := 0.25
const BEAM_LEN := 1.1
const BEAM_H := 0.18
const BRICK_TEX := "res://assets/maps/townhouses/brick.png"
const BRICK_SHADER := "res://shaders/brick_paint.gdshader"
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
const FRAME := Color(0.86, 0.84, 0.78) # witte kozijnen en afdekkingen
const GLASS := Color(0.16, 0.22, 0.31) # donkerblauw glas, licht genoeg om in de schaduw te lezen
const GLASS_LIT := Color(1.0, 0.78, 0.46) # warm verlicht raam
const WOOD := Color(0.22, 0.13, 0.09)
const STONE := Color(0.32, 0.3, 0.27)
const ROOF := Color(0.24, 0.29, 0.27)

var houses := 0
var colliders := 0
var windows := 0
var lit_windows := 0
var _stone: Array[Transform3D] = [] # gevels en topgevels
var _stone_colors: Array[Color] = []
var _trim: Array[Transform3D] = [] # kozijnen, deuren, stoepen, balken, daken, afdekkingen
var _trim_colors: Array[Color] = []
var _glass: Array[Transform3D] = []
var _glass_tones: Array[Color] = []


func _ready() -> void:
	var z := Z_FROM
	var i := 0
	var last_z := Z_FROM
	while z < Z_TO - MIN_W:
		var w := _pick(i * 3 + 1, MIN_W, MAX_W)
		var h := _pick(i * 5 + 2, MIN_H, MAX_H)
		_house(z, w, h, i, FACADES[i % FACADES.size()])
		last_z = z + w
		z += w
		i += 1
	# Kopgevels: de eindpanden hebben ook ramen op de zijde die naar de kade kijkt.
	_end_windows(Z_FROM, -1.0, 30)
	_end_windows(last_z, 1.0, 40)
	_build()
	print("TownhousesRow: %d panden, %d colliders, %d ramen (%d verlicht)" % [houses, colliders, windows, lit_windows])


## Deterministisch pseudo-random per index, zodat de rij elke run gelijk is.
func _pick(seed_i: int, lo: float, hi: float) -> float:
	var v := absf(sin(float(seed_i) * 12.9898 + 78.233) * 43758.5453)
	return lo + (hi - lo) * fmod(v, 1.0)


func _house(z0: float, w: float, h: float, idx: int, colour: Color) -> void:
	var cz := z0 + w * 0.5
	var cx := FACADE_X + DEPTH * 0.5
	houses += 1
	_add_collider(Vector3(cx, h * 0.5, cz), Vector3(DEPTH, h, w - 0.14))
	_stone.append(Transform3D(Basis.from_scale(Vector3(DEPTH, h, w - 0.14)), Vector3(cx, h * 0.5, cz)))
	_stone_colors.append(colour)
	# Kroonlijst.
	_trim.append(Transform3D(Basis.from_scale(Vector3(DEPTH + CORNICE_OUT, CORNICE_H, w - 0.02)), Vector3(cx + CORNICE_OUT * 0.5, h - CORNICE_H * 0.5, cz)))
	_trim_colors.append(TRIM)
	# Zadeldak: twee hellingen met de nok evenwijdig aan de straat, boven de goot.
	var slope := 0.55
	var half := DEPTH * 0.5
	var roof_len := half / cos(slope)
	for side in [-1.0, 1.0]:
		var b := Basis(Vector3.BACK, side * slope) * Basis.from_scale(Vector3(roof_len, 0.18, w - 0.15))
		_trim.append(Transform3D(b, Vector3(FACADE_X + DEPTH * 0.5 + side * half * 0.5, h + half * 0.5 * sin(slope), cz)))
		_trim_colors.append(ROOF)
	_gable(idx, w, h, cz, colour)
	# Ramen: hoog en smal, tot vier per verdieping, minstens twee verdiepingen.
	var cols := clampi(int(round((w - 1.0) / 1.75)), 3, 4)
	var step := (w - 1.1) / float(cols)
	for f in 4:
		var y := 1.85 + float(f) * FLOOR_H
		if y + WIN_H * 0.5 > h - CORNICE_H - 0.3:
			break
		for c in cols:
			var wz := cz - (w - 1.1) * 0.5 + step * (float(c) + 0.5)
			_window(Vector3(FRAME_X, y, wz), 0.0, idx * 5 + f * 3 + c)
	# Deur, stoepje en kelderingang op de begane grond.
	var dz := cz + (w * 0.5 - 2.2) * (1.0 if idx % 2 == 0 else -1.0)
	_trim.append(Transform3D(Basis.from_scale(Vector3(0.06, 2.15, 1.15)), Vector3(FACADE_X - 0.02, 1.1, dz)))
	_trim_colors.append(WOOD)
	_trim.append(Transform3D(Basis.from_scale(Vector3(0.5, 0.16, 1.5)), Vector3(FACADE_X - 0.25, 0.08, dz)))
	_trim_colors.append(STONE)
	_trim.append(Transform3D(Basis.from_scale(Vector3(0.35, 0.32, 1.4)), Vector3(FACADE_X - 0.18, 0.16, dz)))
	_trim_colors.append(STONE)
	if w > 6.2:
		_trim.append(Transform3D(Basis.from_scale(Vector3(0.9, 0.1, 1.2)), Vector3(FACADE_X - 0.55, 0.05, dz - 1.6)))
		_trim_colors.append(STONE)
		_trim.append(Transform3D(Basis.from_scale(Vector3(0.7, 0.08, 1.3)), Vector3(FACADE_X - 0.3, 0.9, dz - 1.6)))
		_trim_colors.append(TRIM)
	# Hijsbalk bovenin.
	_trim.append(Transform3D(Basis.from_scale(Vector3(BEAM_LEN, BEAM_H, BEAM_H)), Vector3(FACADE_X - BEAM_LEN * 0.5, h - 1.1, cz)))
	_trim_colors.append(TRIM)


## Eén raam: kozijn met middenstijl en tussenlat, glas en een onderdorpel. `turn` draait het raam
## naar een kopgevel (0 = voorgevel op -x, 0,5 = zijgevel op z).
func _window(at: Vector3, turn: float, seed_i: int) -> void:
	var rot := Basis(Vector3.UP, turn * PI)
	var half_w := WIN_W * 0.5
	var half_h := WIN_H * 0.5
	var pieces := [
		[Vector3(0.12, 0.16, WIN_W + 0.26), Vector3(0.0, half_h + 0.05, 0.0)],
		[Vector3(0.12, 0.16, WIN_W + 0.26), Vector3(0.0, -half_h - 0.05, 0.0)],
		[Vector3(0.12, WIN_H + 0.26, 0.16), Vector3(0.0, 0.0, -half_w - 0.06)],
		[Vector3(0.12, WIN_H + 0.26, 0.16), Vector3(0.0, 0.0, half_w + 0.06)],
		[Vector3(0.12, WIN_H, 0.09), Vector3(0.0, 0.0, 0.0)],
		[Vector3(0.10, 0.08, WIN_W), Vector3(-0.01, 0.12, 0.0)],
	]
	for p in pieces:
		var local: Vector3 = p[1]
		_trim.append(Transform3D(rot * Basis.from_scale(p[0]), at + rot * local))
		_trim_colors.append(FRAME)
	_glass.append(Transform3D(rot * Basis.from_scale(Vector3(0.025, WIN_H, WIN_W)), at + rot * Vector3(0.03, 0.0, 0.0)))
	var lit := seed_i % 6 < 2
	_glass_tones.append(GLASS_LIT if lit else GLASS)
	windows += 1
	if lit:
		lit_windows += 1


## Ramen op een kopgevel: `outward` is -1 voor de zuidkant van de rij, +1 voor de noordkant.
func _end_windows(z_face: float, outward: float, seed_i: int) -> void:
	var cx := FACADE_X + DEPTH * 0.55
	for f in 2:
		var y := 3.2 + float(f) * FLOOR_H
		_window(Vector3(cx, y, z_face + outward * 0.06), outward * 0.5, seed_i + f)


## Vier geveltoppen: trap, hals, klok en lijst, in dezelfde steen als het pand.
func _gable(idx: int, w: float, h: float, cz: float, colour: Color) -> void:
	var kind := idx % 4
	var top := h
	var width := w - 0.6
	var depth := DEPTH * 0.9
	if kind == 0: # trapgevel: vijf treden naar binnen, elk met een witte afdekking
		for s in 5:
			var frac := 1.0 - float(s) * 0.18
			var y := top + 0.28 + float(s) * 0.55
			_stone.append(Transform3D(Basis.from_scale(Vector3(depth, 0.55, width * frac)), Vector3(FACADE_X + depth * 0.5, y, cz)))
			_stone_colors.append(colour)
			_trim.append(Transform3D(Basis.from_scale(Vector3(depth + 0.04, 0.09, width * frac + 0.04)), Vector3(FACADE_X + depth * 0.5, y + 0.32, cz)))
			_trim_colors.append(FRAME)
	elif kind == 1: # halsgevel: smalle hals met een blok erop
		_stone.append(Transform3D(Basis.from_scale(Vector3(depth, 1.5, width * 0.42)), Vector3(FACADE_X + depth * 0.5, top + 0.75, cz)))
		_stone_colors.append(colour)
		_stone.append(Transform3D(Basis.from_scale(Vector3(depth, 0.95, width * 0.7)), Vector3(FACADE_X + depth * 0.5, top + 1.95, cz)))
		_stone_colors.append(colour)
		_trim.append(Transform3D(Basis.from_scale(Vector3(depth + 0.04, 0.10, width * 0.7 + 0.04)), Vector3(FACADE_X + depth * 0.5, top + 2.47, cz)))
		_trim_colors.append(FRAME)
	elif kind == 2: # klokgevel: een brede boog in drie blokken
		_stone.append(Transform3D(Basis.from_scale(Vector3(depth, 0.75, width * 0.9)), Vector3(FACADE_X + depth * 0.5, top + 0.37, cz)))
		_stone_colors.append(colour)
		_stone.append(Transform3D(Basis.from_scale(Vector3(depth, 0.75, width * 0.6)), Vector3(FACADE_X + depth * 0.5, top + 1.12, cz)))
		_stone_colors.append(colour)
		_stone.append(Transform3D(Basis.from_scale(Vector3(depth, 0.65, width * 0.28)), Vector3(FACADE_X + depth * 0.5, top + 1.82, cz)))
		_stone_colors.append(colour)
		_trim.append(Transform3D(Basis.from_scale(Vector3(depth + 0.04, 0.10, width * 0.28 + 0.04)), Vector3(FACADE_X + depth * 0.5, top + 2.19, cz)))
		_trim_colors.append(FRAME)
	else: # lijstgevel: alleen een extra lijst, geen top
		_stone.append(Transform3D(Basis.from_scale(Vector3(DEPTH + 0.18, 0.26, width + 0.05)), Vector3(FACADE_X + DEPTH * 0.5, top + 0.13, cz)))
		_stone_colors.append(colour)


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


## Drie draw calls: steen (instance-kleur + baksteentextuur), schrijnwerk en glas.
func _build() -> void:
	if not _stone.is_empty():
		var mmi := _multimesh(_stone, _stone_colors, "Stone")
		var mat := ShaderMaterial.new()
		mat.shader = load(BRICK_SHADER)
		mat.set_shader_parameter("tex", load(BRICK_TEX))
		mat.set_shader_parameter("tex_scale", TEX_SCALE)
		mat.set_shader_parameter("tex_mix", TEX_MIX)
		mmi.material_override = mat
		add_child(mmi)
	if not _trim.is_empty():
		var mmi := _multimesh(_trim, _trim_colors, "Trim")
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.72
		mmi.material_override = m
		add_child(mmi)
	if not _glass.is_empty():
		var mmi := _multimesh(_glass, _glass_tones, "Glass")
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.metallic = 0.35
		m.roughness = 0.22
		mmi.material_override = m
		add_child(mmi)


func _multimesh(xforms: Array[Transform3D], colors: Array[Color], node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.use_colors = true
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	return mmi
