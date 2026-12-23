class_name StreakDefs
extends RefCounted
## Killstreak catalog (#387): the streaks a player can pick, what each costs in kills, its name and
## blurb, and whether a bot may use it. The menu lists this table in this order (by cost), the server
## validates a pick against it, and Streaks awards and fires the chosen ones.
## A charge stays a bit in Game.streak_charges keyed by id, so an unchanged pick earns and fires
## exactly what it did before (#387: replay unchanged).

const MAX_SLOTS := 3
## #146 chose this spelling on purpose; Game.RCXD_DISPLAY_NAME and the kill feed read it from here (#529).
const RCXD_NAME := "RCXplodie"

const CATALOG: Array[Dictionary] = [
	{"id": &"uav", "kills": 3, "style": 400, "name": "UAV",
		"blurb": "25 s radar: your team sees the enemy on the minimap.", "bots": true},
	{"id": &"shield", "kills": 3, "style": 400, "name": "Crystal Shield",
		"blurb": "50 armour on top of what you have, until it breaks.", "bots": true},
	{"id": &"blackout", "kills": 3, "style": 400, "name": "Blackout",
		"blurb": "20 s of noise on the enemy's minimap; takes down their UAV.", "bots": false},
	{"id": &"rcxd", "kills": 5, "style": 1000, "name": RCXD_NAME,
		"blurb": "Drive a remote car and blow it up next to the enemy.", "bots": true},
	{"id": &"meteor", "kills": 5, "style": 1000, "name": "Meteor",
		"blurb": "Shoot up, pick a spot and come down on it.", "bots": false},
	{"id": &"gravity", "kills": 5, "style": 1000, "name": "Gravity Bomb",
		"blurb": "Throw it: it pulls enemies in and then blows up.", "bots": true},
	{"id": &"los", "kills": 7, "style": 1600, "name": "LOS",
		"blurb": "Your hands leave the body and fight on their own.", "bots": false},
	{"id": &"overdrive", "kills": 7, "style": 1600, "name": "Overdrive",
		"blurb": "10 s: faster, endless wallruns, dives on tap, a lunge on every gun.", "bots": true},
]


static func def(id: StringName) -> Dictionary:
	for d in CATALOG:
		if StringName(d["id"]) == id:
			return d
	return {}


static func has(id: StringName) -> bool:
	return not def(id).is_empty()


static func kills(id: StringName) -> int:
	return int(def(id).get("kills", 0))


## #494: what the streak costs in style points in a style mode (kills stay the cost elsewhere).
## Constants on purpose: the first values come from a bot measurement, a playtest will tune them.
static func style(id: StringName) -> int:
	return int(def(id).get("style", 0))


static func name_of(id: StringName) -> String:
	return str(def(id).get("name", String(id)))


static func blurb(id: StringName) -> String:
	return str(def(id).get("blurb", ""))


static func bots_allowed(id: StringName) -> bool:
	return bool(def(id).get("bots", false))


## The charge bit for a streak id. One bit per id, so the old three keep their bits and a replay of
## an unchanged pick stays identical.
static func bit(id: StringName) -> int:
	match id:
		&"uav":
			return GameState.CHARGE_RADAR
		&"rcxd":
			return GameState.CHARGE_RCXD
		&"los":
			return GameState.CHARGE_LOS
		&"overdrive":
			return GameState.CHARGE_OVERDRIVE
		&"shield":
			return GameState.CHARGE_SHIELD
		&"blackout":
			return GameState.CHARGE_BLACKOUT
		&"meteor":
			return GameState.CHARGE_METEOR
		&"gravity":
			return GameState.CHARGE_GRAVITY
	return 0


## The default pick: UAV, RCXplodie, LOS. An untouched settings file earns exactly what it used to.
static func default_ids() -> Array:
	return [&"uav", &"rcxd", &"los"]


## A bot's pick: one streak a bot may use per kill cost, like a player's. Which one follows from its
## peer id (-1, -2, ...), so a bot keeps the same pick all match and a replay sees the same bots. Per
## cost the choice moves a bit further along the id, so the bots mix the streaks instead of coming in two kinds.
static func bot_ids(peer_id: int) -> Array:
	var by_cost := {} # kills -> ids, in catalog order (which runs by cost)
	for d in CATALOG:
		if bool(d["bots"]):
			by_cost.get_or_add(int(d["kills"]), []).append(StringName(d["id"]))
	var out: Array = []
	var n := maxi(-peer_id - 1, 0)
	for cost in by_cost:
		n >>= 1
		var ids: Array = by_cost[cost]
		out.append(ids[n % ids.size()])
	return out


## True when two ids in the list cost the same kills: both would bank on the same kill, so only one
## may be picked. Unknown ids are ignored.
static func cost_conflict(ids: Array) -> bool:
	var seen := {}
	for raw in ids:
		var k := kills(StringName(raw))
		if k <= 0:
			continue
		if seen.has(k):
			return true
		seen[k] = true
	return false


## Validates a pick: known ids only, no duplicates, at most MAX_SLOTS, and no two streaks with the
## same kill cost. Sorted by kill cost. An invalid pick becomes the default, so a stale or forged
## settings file never leaves a player without streaks. The menu warns about a shared cost first.
static func sanitize(raw: Variant) -> Array:
	var ids: Array = []
	var list: Array = []
	if raw is Array:
		list = raw
	elif raw is PackedStringArray:
		list = Array(raw) # settings.cfg stores the pick as a PackedStringArray
	for e in list:
		var id := StringName(str(e))
		if not has(id) or ids.has(id):
			continue
		ids.append(id)
	if ids.is_empty() or ids.size() > MAX_SLOTS or cost_conflict(ids):
		return default_ids()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return kills(a) < kills(b))
	return ids
