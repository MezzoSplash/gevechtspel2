extends Node3D
## Detail op de Foundry (#322, stijl A-familie: gieterij). Alles visueel: MultiMeshes zonder collider,
## dus geometrie, collision, bot-routes, spawns en NET_VERSION blijven zoals ze zijn.
##
## Wat er bij komt:
## - leidingen langs de buitenmuren met ventielen, zoals in een echte gieterij;
## - kettingen met een haakblok onder de twee kraanbalken;
## - gloeiend metaal op de tap van de oven en in de lepels (alleen emissie);
## - gevaarstrepen op de vloer om de twee gietlijnen;
## - teamkleur-accenten op de mezzanine-leuningen, zodat je aan de rail ziet welke kant je op kijkt;
## - de streep halverwege de wandsurf op het vlak in plaats van ernaast (#568);
## - steunen onder de bordessen en hellingen van bunker en haldak (#568).
##
## Elk onderdeel hangt ergens aan vast. Bouw een transform met `box`, `rod` of `beam`: `Basis(a, b, c)`
## neemt assen en geen maten, en `basis.scaled` schaalt na de draaiing (#568). Alle meshes zijn 1 m, dus
## de schaal is de maat. `tools/check_map_detail` houdt dat vast.
const HX := 32.0 # binnenkant van de buitenmuren (tools/gen_foundry.py)
const HZ := 45.0
const PIPE_Y := [3.2, 6.8]
const PIPE_R := 0.16
const STEAM_R := 0.096 # de dunnere stoomleiding eronder
const STEAM_DROP := 0.45
const PIPE_GAP := 0.02
const VALVE_EVERY := 9.0
const VALVE := Vector3(0.36, 0.5, 0.34) # langs de leiding, hoog, van de muur af
## Vrije stukken west-muur; oost is de halve draai. Ertussen liggen de wandsurf en de bunker.
const WEST_FREE := [[-45.0, -25.6], [36.0, 45.0]]
const CRANE_Z := [20.0, -20.0]
const CRANE_UNDER := 10.94 # onderkant van de gele rand onder de balk
const CHAIN_X := [-24.0, -18.0, -12.0, 12.0, 18.0, 24.0] # niet midden in de doorloop van de hal
const CHAIN_LEN := 2.4
const LINK := Vector3(0.1, 0.2, 0.04)
const LINK_PITCH := 0.16
const HOOK := Vector3(0.22, 0.3, 0.22)
const STRIPE_W := 0.14
const STRIPE_T := 0.012
const RAIL_T := 0.06
const SURF_MARK := Vector3(4.0, 0.03, 0.35) # de maat die de generator eraan geeft
const STEEL_W := 0.2
const GIRDER_D := 0.4 # hoogte van de liggers onder een helling
const TOE_FILL := 0.95 # de voet is dicht tot hier: een bukkende speler (1,0 m) kan er niet onder

const IRON := Color(0.44, 0.42, 0.4)
const RUST := Color(0.6, 0.36, 0.26)
const HAZARD := Color(0.86, 0.68, 0.16)
const HOT := Color(1.0, 0.55, 0.2)
const TEAM_BLUE := Color(0.27, 0.46, 0.62)
const TEAM_ORANGE := Color(0.7, 0.44, 0.18)

var pipes: Array[Transform3D] = []
var valves: Array[Transform3D] = []
var chains: Array[Transform3D] = []
var hot: Array[Transform3D] = [] # ronde spiegels in de lepels
var hot_tap: Array[Transform3D] = []
var hazard: Array[Transform3D] = []
var rail_blue: Array[Transform3D] = []
var rail_orange: Array[Transform3D] = []
var steel: Array[Transform3D] = []
var toes: Array[Transform3D] = []


func _ready() -> void:
	_wall_pipes()
	_crane_chains()
	_hot_spots()
	_floor_stripes()
	_rail_accents()
	_supports()
	_surf_marks()
	_build()
	print("FoundryDetail: %d leidingen, %d ventielen, %d kettingdelen, %d gloeiende vlakken, %d strepen, %d steundelen" % [
		pipes.size(), valves.size(), chains.size(), hot.size() + hot_tap.size(), hazard.size(), steel.size() + toes.size()])


# --- transforms -------------------------------------------------------------


## Rechte doos van `size` meter, eventueel gedraaid.
static func box(size: Vector3, at: Vector3, turn := Basis.IDENTITY) -> Transform3D:
	return Transform3D(turn.scaled_local(size), at)


## Doos van `a` naar `b`, `w` breed en `d` hoog. Lokaal loopt Z langs de lengte.
static func beam(a: Vector3, b: Vector3, w: float, d: float) -> Transform3D:
	var dir := (b - a).normalized()
	return box(Vector3(w, d, a.distance_to(b)), (a + b) * 0.5, Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT))


## Ronde staaf van `a` naar `b`. Een cilinder staat langs Y.
static func rod(a: Vector3, b: Vector3, r: float) -> Transform3D:
	var dir := (b - a).normalized()
	return box(Vector3(r * 2.0, a.distance_to(b), r * 2.0), (a + b) * 0.5, Basis(Quaternion(Vector3.UP, dir)))


## De halve draai: van de blauwe helft naar de oranje.
static func turned(xf: Transform3D) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * xf


# --- onderdelen -------------------------------------------------------------


## Twee leidingen boven elkaar, elk met een dunne stoomleiding eronder. Noord en zuid lopen van hoek
## tot hoek. West en oost stoppen in de bunkermuur en, voor de wandsurf, in een standpijp naar de vloer.
func _wall_pipes() -> void:
	var off := PIPE_R + PIPE_GAP
	var steam_off := STEAM_R + PIPE_GAP
	for turn in [false, true]:
		var part: Array[Transform3D] = []
		var rings: Array[Transform3D] = []
		for y: float in PIPE_Y:
			var low := y - STEAM_DROP
			part.append(rod(Vector3(-HX, y, HZ - off), Vector3(HX, y, HZ - off), PIPE_R))
			part.append(rod(Vector3(-HX, low, HZ - steam_off), Vector3(HX, low, HZ - steam_off), STEAM_R))
			_valves(rings, Vector3(-HX, y, HZ - off), Vector3(HX, y, HZ - off))
			for run in WEST_FREE:
				var a := Vector3(-HX + off, y, run[0])
				var b := Vector3(-HX + off, y, run[1])
				part.append(rod(a, b, PIPE_R))
				part.append(rod(Vector3(-HX + steam_off, low, run[0]), Vector3(-HX + steam_off, low, run[1]), STEAM_R))
				_valves(rings, a, b)
		var riser := Vector3(-HX + off, 0.0, float(WEST_FREE[0][1]))
		part.append(rod(riser, riser + Vector3.UP * (float(PIPE_Y[-1]) + PIPE_R), PIPE_R))
		for xf in part:
			pipes.append(turned(xf) if turn else xf)
		for xf in rings:
			valves.append(turned(xf) if turn else xf)


## Een kraag om de leiding om de 9 m, vanaf het midden, nooit in een hoek.
func _valves(out: Array[Transform3D], a: Vector3, b: Vector3) -> void:
	var span := a.distance_to(b)
	var dir := (b - a) / span
	var turn := Basis.IDENTITY if absf(dir.x) > 0.5 else Basis(Vector3.UP, PI * 0.5)
	var n := maxi(1, int((span - 2.0) / VALVE_EVERY))
	for i in n:
		out.append(box(VALVE, a + dir * (span * 0.5 + (float(i) - float(n - 1) * 0.5) * VALVE_EVERY), turn))


## Kettingen onder de kraanbalken: platte schakels om en om gedraaid, met een haakblok eronder.
func _crane_chains() -> void:
	var links := int(CHAIN_LEN / LINK_PITCH)
	for z: float in CRANE_Z:
		for x: float in CHAIN_X:
			for i in links:
				var turn := Basis(Vector3.UP, PI * 0.5 * float(i % 2))
				chains.append(box(LINK, Vector3(x, CRANE_UNDER - LINK.y * 0.5 - LINK_PITCH * float(i), z), turn))
			chains.append(box(HOOK, Vector3(x, CRANE_UNDER - LINK_PITCH * float(links) - HOOK.y * 0.5, z)))


## Heet metaal: een plaat op de tap van de oven, en een spiegel boven in elke lepel.
func _hot_spots() -> void:
	# De tap is 1,2 breed en 1,3 hoog en steekt van z 2,75 (de band om de oven) tot 3,8 uit.
	hot_tap.append(box(Vector3(0.8, 0.04, 0.95), Vector3(0.0, 1.32, 3.225)))
	for spot in [[Vector3(8.0, 8.7, 20.0), 1.5], [Vector3(6.5, 3.0, 19.6), 1.4]]:
		var d: float = (float(spot[1]) - 0.2) * 2.0
		var xf := box(Vector3(d, 0.04, d), spot[0] + Vector3.UP * 0.02)
		hot.append(xf)
		hot.append(turned(xf))


## Gevaarstrepen op de vloer om de gietlijn (RollerTrack: x 3..11, z 1..2,6) in elke helft van de hal.
func _floor_stripes() -> void:
	var x0 := 2.85
	var x1 := 11.15
	var z0 := 0.7
	var z1 := 2.9
	var y := STRIPE_T * 0.5
	for xf in [
		box(Vector3(x1 - x0, STRIPE_T, STRIPE_W), Vector3((x0 + x1) * 0.5, y, z0)),
		box(Vector3(x1 - x0, STRIPE_T, STRIPE_W), Vector3((x0 + x1) * 0.5, y, z1)),
		box(Vector3(STRIPE_W, STRIPE_T, z1 - z0 - STRIPE_W), Vector3(x0 + STRIPE_W * 0.5, y, (z0 + z1) * 0.5)),
		box(Vector3(STRIPE_W, STRIPE_T, z1 - z0 - STRIPE_W), Vector3(x1 - STRIPE_W * 0.5, y, (z0 + z1) * 0.5)),
	]:
		hazard.append(xf)
		hazard.append(turned(xf))


## Teamkleur als strip bovenop de mezzanine-leuningen: _B blauw, _O oranje.
func _rail_accents() -> void:
	for n in get_parent().get_children():
		if not (n is CSGBox3D):
			continue
		var nm := String(n.name).to_lower()
		if not nm.begins_with("mezzrail"):
			continue
		var rail := n as CSGBox3D
		var xf := box(Vector3(rail.size.x, RAIL_T, rail.size.z), rail.global_position + Vector3.UP * (rail.size.y + RAIL_T) * 0.5)
		if nm.ends_with("_b"):
			rail_blue.append(xf)
		elif nm.ends_with("_o"):
			rail_orange.append(xf)


## Steunen (#568): de bordessen en hellingen van bunker en haldak hingen los in de lucht. Zonder collider,
## dus niets staat waar je loopt: schoren zitten tegen een muur boven hoofdhoogte, liggers vlak onder de
## helling, en de dichte voet zit waar je ook bukkend niet onder past.
func _supports() -> void:
	# Vlak van de muur, buitenkant, onderkant, voet van de schoor, z van de consoles.
	_landing(-22.0, -18.4, 9.7, 7.0, [28.15, 31.8, 35.4])
	_landing(12.0, 15.5, 7.0, 4.7, [10.0, 11.8, 13.65])
	_ramp("BunkerRamp_B", Vector3(-22.12, 3.0, 26.0), 0.52)
	_ramp("RoofRamp_B", Vector3(11.88, 2.7, 14.0), 0.7)


func _steel_h(xf: Transform3D) -> void:
	steel.append(xf)
	steel.append(turned(xf))


## Consoles onder een bordes: een stijl op de muur, een ligger onder de plaat en een schoor ertussen.
func _landing(x_wall: float, x_out: float, under: float, foot: float, zs: Array) -> void:
	var tip := x_out - 0.25
	var h := STEEL_W
	for z: float in zs:
		_steel_h(box(Vector3(0.12, under - foot + 0.2, STEEL_W), Vector3(x_wall + 0.06, (under + foot - 0.2) * 0.5, z)))
		_steel_h(box(Vector3(tip - x_wall, h, STEEL_W), Vector3((x_wall + tip) * 0.5, under - h * 0.5, z)))
		_steel_h(beam(Vector3(x_wall + 0.06, foot, z), Vector3(tip - 0.2, under - h * 0.75, z), 0.14, 0.14))
	# Randligger die de consoles verbindt.
	_steel_h(box(Vector3(0.12, h, float(zs[-1]) - float(zs[0]) + STEEL_W), Vector3(tip, under - h * 0.5, (float(zs[0]) + float(zs[-1])) * 0.5)))


## Twee liggers langs de onderkant van een helling met dwarsbalken, een dichte voet, en vanaf `wall` twee
## schoren naar de liggers op `at` (0 = voet, 1 = top).
func _ramp(node_name: String, wall: Vector3, at: float) -> void:
	var ramp := get_parent().get_node_or_null(node_name) as CSGBox3D
	if ramp == null:
		return
	var rx := ramp.global_transform
	var size := ramp.size
	# Langs de helling omhoog, en van de onderkant af.
	var up := rx.basis.z if rx.basis.z.y > 0.0 else -rx.basis.z
	var side := rx.basis.x
	var down := -rx.basis.y
	var under := rx.origin + down * size.y * 0.5
	var flat := Vector3(up.x, 0.0, up.z).normalized()
	var slope := up.y / Vector2(up.x, up.z).length()
	# De voet: een wig van de vloer tot TOE_FILL onder de helling.
	var floor_at := under - up * (under.y / up.y) # hier raakt de onderkant de vloer
	var run := TOE_FILL / slope
	var wig := Basis(flat, Vector3.UP, flat.cross(Vector3.UP))
	var toe := box(Vector3(run, TOE_FILL, size.x), floor_at + flat * run * 0.5 + Vector3.UP * TOE_FILL * 0.5, wig)
	toes.append(toe)
	toes.append(turned(toe))
	# De liggers: van in de wig tot tegen de eerste console van het bordes.
	var s0 := (floor_at - under).dot(up) + (GIRDER_D + 0.05) / up.y
	var s1 := size.z * 0.5
	var mid := down * GIRDER_D * 0.5
	var inset := size.x * 0.5 - 0.3
	for sx in [-1.0, 1.0]:
		var o: Vector3 = under + mid + side * inset * sx
		_steel_h(beam(o + up * s0, o + up * s1, STEEL_W, GIRDER_D))
	var n := int((s1 - s0) / 2.6)
	for i in range(1, n + 1):
		var c: Vector3 = under + down * GIRDER_D * 0.4 + up * lerpf(s0, s1, float(i) / float(n + 1))
		_steel_h(beam(c - side * inset, c + side * inset, 0.14, GIRDER_D * 0.6))
	for sx in [-1.0, 1.0]:
		var tip: Vector3 = under + down * GIRDER_D * 0.8 + side * inset * sx + up * lerpf(-size.z * 0.5, size.z * 0.5, at)
		_steel_h(beam(wall, tip, 0.14, 0.14))


## De streep van de versnelstrook halverwege elke wandsurf lag plat op de hoogte van de voet, dus de helft hing
## in de lucht. Hier ligt hij op het schuine vlak. Alleen de streep: het vak dat je versnelt blijft staan.
func _surf_marks() -> void:
	for half in ["B", "O"]:
		var surf := get_parent().get_node_or_null("SurfFlank_" + half) as CSGPolygon3D
		var mark := get_parent().get_parent().get_node_or_null("StripFlankMid_%s/Mark" % half) as MeshInstance3D
		if surf == null or mark == null:
			continue
		var toe := surf.polygon[1]
		var up := (surf.polygon[2] - toe).normalized()
		var at := toe + up * (SURF_MARK.x * 0.5 + 0.2)
		var along := (surf.global_transform.affine_inverse() * mark.global_position).z
		var face := Basis(Vector3(up.x, up.y, 0.0), Vector3(up.y, -up.x, 0.0), Vector3.FORWARD)
		mark.global_transform = surf.global_transform * box(SURF_MARK, Vector3(at.x, at.y, along), face)


# --- bouwen -----------------------------------------------------------------


func _build() -> void:
	var iron := _solid(IRON, 0.55, 0.35)
	_add(pipes, _cylinder(8), iron, "Pipes")
	_add(valves, BoxMesh.new(), _solid(RUST, 0.7, 0.2), "Valves")
	_add(chains, BoxMesh.new(), _solid(IRON, 0.5, 0.5), "Chains")
	_add(hazard, BoxMesh.new(), _solid(HAZARD, 0.7, 0.0), "Hazard")
	_add(rail_blue, BoxMesh.new(), _solid(TEAM_BLUE, 0.55, 0.0), "RailBlue")
	_add(rail_orange, BoxMesh.new(), _solid(TEAM_ORANGE, 0.55, 0.0), "RailOrange")
	# Heet metaal licht zelf: emissie, geen lichtbron (dat kost te veel).
	var glow := StandardMaterial3D.new()
	glow.albedo_color = HOT
	glow.emission_enabled = true
	glow.emission = HOT
	glow.emission_energy_multiplier = 2.2
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add(hot, _cylinder(20), glow, "HotMetal")
	_add(hot_tap, BoxMesh.new(), glow, "HotTap")
	_add(steel, BoxMesh.new(), iron, "Supports", true)
	# De voet is van hetzelfde beton als de helling erboven; wereld-UV, want de wig is geschaald.
	var wig := PrismMesh.new()
	wig.left_to_right = 1.0
	var beton: Material = _solid(IRON, 0.9, 0.0)
	var ramp := get_parent().get_node_or_null("BunkerRamp_B") as CSGBox3D
	if ramp != null and ramp.material is StandardMaterial3D:
		beton = ramp.material.duplicate()
		(beton as StandardMaterial3D).uv1_world_triplanar = true
	_add(toes, wig, beton, "RampToes", true)


## Laag-poly: een leiding is een silhouet, geen model. Hoogte 1 (standaard 2), zodat de schaal de maat is.
func _cylinder(sides: int) -> CylinderMesh:
	var cyl := CylinderMesh.new()
	cyl.height = 1.0
	cyl.radial_segments = sides
	cyl.rings = 1
	return cyl


func _add(xforms: Array[Transform3D], mesh: Mesh, mat: Material, node_name: String, shadow := false) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadow:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _solid(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m
