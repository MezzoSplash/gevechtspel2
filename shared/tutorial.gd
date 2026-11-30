class_name Tutorial
extends RefCounted
## #429: de movement-tutorial als Trials-lijn. Eén techniek per stap; het checkpoint telt pas als de
## speler de techniek sinds het vorige checkpoint echt deed (move_fx / grapple-state, dezelfde bron als
## de chip van de speed meter).
##
## Deze klasse kent alleen de tekstkant: de prompt met de eigen toetsen van de speler, en de vlag of de
## les al eens is aangeboden. De run zelf zit in scripts/tutorial_run.gd, de baan in
## scripts/tutorial_map.gd, de data in data/trials/tutorial.json.
const SAVE_PATH := "user://tutorial.cfg"
const MAP_ID := &"tutorial"
## Scheiding tussen titel, binding en uitleg. Eén regel, geen lap tekst (wens Gianni).
const SEP := "  ·  "


## De prompt voor een stap, met de echte bindingen uit de instellingen van deze speler: herbinden
## verandert de tekst mee. Zonder acties blijft alleen de titel en de uitleg over.
static func prompt(g: Node, step: Dictionary) -> String:
	var title := String(step.get("title", ""))
	var tip := String(step.get("tip", ""))
	var keys: PackedStringArray = []
	for a in step.get("actions", []):
		var t := ""
		if g != null and g.has_method("binding_text"):
			t = String(g.binding_text(String(a)))
		if not t.is_empty() and not keys.has(t):
			keys.append(t)
	var bind := " + ".join(keys)
	var line := title
	if not bind.is_empty():
		line += SEP + bind
	if not tip.is_empty():
		line += (" " if not bind.is_empty() else SEP) + tip
	return line


## De techniek van een stap, kort: "sprint", "slide", "dive_roll", "wallrun", "walljump", "surf",
## "grapple", "finish".
static func tech_of(step: Dictionary) -> String:
	return String(step.get("tech", ""))


## Is de les al eens aangeboden? Dan biedt de menu hem niet meer aan bij de eerste start.
static func seen() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	return bool(cfg.get_value("tutorial", "seen", false))


static func mark_seen() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("tutorial", "seen", true)
	cfg.save(SAVE_PATH)


## Voor de check: de vlag weer weghalen, zodat de eerste-start-aanbieding opnieuw te testen is.
static func reset_seen() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("tutorial", "seen", false)
	cfg.save(SAVE_PATH)
