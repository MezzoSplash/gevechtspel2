class_name CareerStats
extends RefCounted
## #428: wat er tussen sessies van het eigen spel bewaard blijft: kills (tegen spelers en tegen bots apart),
## deaths, verdiende style, de beste combo en trick, per wapen, per trick en per map. Lokaal, in
## `user://career.json`, met een versie. Geen server-authority: zonder online ranglijst valt er niets te
## winnen met vervalsen, en zo hoeft het protocol niet te veranderen.
## De uitdagingen (CHALLENGES) rekenen hun voortgang uit deze tellers; alleen welke al gemeld zijn
## ("done") staat apart in het bestand. Kills op bots tellen mee voor de uitdagingen (offline speel je
## tegen bots), de statspagina toont spelers en bots apart.
## De tracker (scripts/career_tracker.gd) voedt dit; de pagina (scripts/career_view.gd) leest het.

const VERSION := 1
const PATH := "user://career.json"
static var path := PATH # checks schrijven elders

## Eén uitdaging: `kind` trick (aantal kills met die trick, eventueel met één wapen), weapon (kills met
## dat wapen), kills (alle kills), combo (één gelande combo van minstens `n` style), style (totaal).
const CHALLENGES: Array[Dictionary] = [
	{"id": "surf10", "kind": "trick", "trick": "surf", "n": 10, "text": "10 SURF KILLs"},
	{"id": "longshot_sniper25", "kind": "trick", "trick": "longshot", "weapon": "sniper", "n": 25,
		"text": "25 LONGSHOTs with the sniper"},
	{"id": "combo2000", "kind": "combo", "n": 2000, "text": "Land a combo of 2 000 style"},
	{"id": "noscope10", "kind": "trick", "trick": "noscope", "n": 10, "text": "10 NOSCOPEs"},
	{"id": "airshot10", "kind": "trick", "trick": "airshot", "n": 10, "text": "10 AIRSHOTs"},
	{"id": "wallrun10", "kind": "trick", "trick": "wallrun", "n": 10, "text": "10 WALLRUN KILLs"},
	{"id": "dive5", "kind": "trick", "trick": "dive", "n": 5, "text": "5 DIVE KILLs"},
	{"id": "grapple5", "kind": "trick", "trick": "grapple", "n": 5, "text": "5 GRAPPLE KILLs"},
	{"id": "spin3", "kind": "trick", "trick": "360noscope", "n": 3, "text": "3 360 NOSCOPEs"},
	{"id": "shotgun50", "kind": "weapon", "weapon": "shotgun", "n": 50, "text": "50 kills with the shotgun"},
	{"id": "kills100", "kind": "kills", "n": 100, "text": "100 kills"},
	{"id": "style25k", "kind": "style", "n": 25000, "text": "Earn 25 000 style"},
]


static func fresh() -> Dictionary:
	return {
		"version": VERSION,
		"kills": {"p": 0, "b": 0},
		"deaths": 0,
		"style": 0,
		"best_combo": 0,
		"best_trick": 0,
		"weapons": {}, # "sniper" -> {"p": n, "b": n}
		"tricks": {}, # "surf" -> {"p": n, "b": n} (Style-ids)
		"trick_weapon": {}, # "longshot@sniper" -> n (spelers en bots samen)
		"maps": {}, # "quay" -> kills
		"done": [], # challenge-ids die al gemeld zijn
	}


## Het bestand, of een lege stand: ontbreekt het, is het kapot of van een andere versie, dan begint de
## telling opnieuw (een oude versie wordt niet half gelezen). Een bestand dat we niet kunnen lezen gaat eerst
## opzij als .bak (#576): de volgende keer opslaan zou de carrière anders voorgoed overschrijven.
static func load_stats() -> Dictionary:
	var d := fresh()
	if not FileAccess.file_exists(path):
		return d
	var json := JSON.new() # de instantie meldt een parse-fout niet als engine-ERROR
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		_set_aside()
		return d
	var parsed: Dictionary = json.data
	if int(parsed.get("version", -1)) != VERSION:
		_set_aside()
		return d
	for k in d.keys():
		var v: Variant = parsed.get(k)
		if v == null:
			continue
		if typeof(d[k]) == TYPE_INT and typeof(v) in [TYPE_INT, TYPE_FLOAT]:
			d[k] = int(v) # JSON geeft getallen als float terug
		elif typeof(v) == typeof(d[k]):
			d[k] = v
	return d


## De naam waaronder een onleesbaar bestand bewaard blijft: .bak, of .bak2, .bak3 … als die er al is, zodat
## een tweede keer de eerste niet wist.
static func _set_aside() -> void:
	var to := path + ".bak"
	var n := 2
	while FileAccess.file_exists(to):
		to = "%s.bak%d" % [path, n]
		n += 1
	if DirAccess.rename_absolute(path, to) == OK:
		print("CAREER: could not read %s, kept it as %s" % [path, to])


## Eerst een tijdelijk bestand, dan hernoemen (#576): valt het spel halverwege uit, dan staat de vorige stand
## er nog.
static func save_stats(d: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var written := f.store_string(JSON.stringify(d, "\t"))
	f.close()
	if not written:
		return false
	return DirAccess.rename_absolute(tmp, path) == OK


static func _bump(bucket: Dictionary, key: String, vs_bot: bool) -> void:
	var row: Dictionary = bucket.get(key, {"p": 0, "b": 0})
	var side := "b" if vs_bot else "p"
	row[side] = int(row.get(side, 0)) + 1
	bucket[key] = row


## Een eigen kill. `tricks`: Style-ids (StringName of String).
static func record_kill(d: Dictionary, weapon: String, tricks: Array, vs_bot: bool, map_id: String) -> void:
	var k: Dictionary = d.kills
	k["b" if vs_bot else "p"] = int(k.get("b" if vs_bot else "p", 0)) + 1
	if weapon != "":
		_bump(d.weapons, weapon, vs_bot)
	for t in tricks:
		var id := str(t)
		_bump(d.tricks, id, vs_bot)
		if weapon != "":
			var tw := "%s@%s" % [id, weapon]
			d.trick_weapon[tw] = int(d.trick_weapon.get(tw, 0)) + 1
	if map_id != "":
		d.maps[map_id] = int(d.maps.get(map_id, 0)) + 1


static func record_death(d: Dictionary) -> void:
	d.deaths = int(d.deaths) + 1


## De uitbetaling van een eigen trick-kill (combo-bank inbegrepen).
static func record_style(d: Dictionary, points: int) -> void:
	if points <= 0:
		return
	d.style = int(d.style) + points
	d.best_trick = maxi(int(d.best_trick), points)


## Een eigen gelande combo.
static func record_combo(d: Dictionary, banked: int) -> void:
	d.best_combo = maxi(int(d.best_combo), banked)


static func total_kills(d: Dictionary) -> int:
	return int(d.kills.get("p", 0)) + int(d.kills.get("b", 0))


static func _both(row: Variant) -> int:
	if not row is Dictionary:
		return 0
	return int((row as Dictionary).get("p", 0)) + int((row as Dictionary).get("b", 0))


## Hoe ver een uitdaging is, afgekapt op het doel.
static func progress(d: Dictionary, c: Dictionary) -> int:
	var n := 0
	match str(c.kind):
		"trick":
			if c.has("weapon"):
				n = int(d.trick_weapon.get("%s@%s" % [c.trick, c.weapon], 0))
			else:
				n = _both(d.tricks.get(str(c.trick)))
		"weapon":
			n = _both(d.weapons.get(str(c.weapon)))
		"kills":
			n = total_kills(d)
		"combo":
			n = int(d.best_combo)
		"style":
			n = int(d.style)
	return mini(n, int(c.n))


static func is_complete(d: Dictionary, c: Dictionary) -> bool:
	return progress(d, c) >= int(c.n)


static func completed_count(d: Dictionary) -> int:
	var n := 0
	for c in CHALLENGES:
		if is_complete(d, c):
			n += 1
	return n


## Uitdagingen die nu af zijn maar nog niet gemeld; zet ze meteen op "done".
static func take_new_done(d: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in CHALLENGES:
		if is_complete(d, c) and not (d.done as Array).has(c.id):
			(d.done as Array).append(c.id)
			out.append(c)
	return out


## Style-labels uit de killfeed ("NOSCOPE + SURF KILL") terug naar ids.
static func trick_ids_from_label(tag: String) -> Array[String]:
	var out: Array[String] = []
	if tag == "":
		return out
	var by_label := {}
	for id in Style.LABELS.keys():
		by_label[str(Style.LABELS[id])] = str(id)
	for part in tag.split(" + ", false):
		var p := part.strip_edges()
		if by_label.has(p):
			out.append(str(by_label[p]))
	return out


## Sleutels van `bucket` op aantal (spelers + bots), meeste eerst, gelijk op naam.
static func top(bucket: Dictionary, n: int) -> Array[String]:
	var keys: Array[String] = []
	for k in bucket.keys():
		keys.append(str(k))
	keys.sort_custom(func(a: String, b: String) -> bool:
		var ca := _both(bucket[a]) if bucket[a] is Dictionary else int(bucket[a])
		var cb := _both(bucket[b]) if bucket[b] is Dictionary else int(bucket[b])
		return ca > cb if ca != cb else a < b)
	return keys.slice(0, n)
