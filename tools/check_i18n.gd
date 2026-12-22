extends Node
## #432: de Nederlandse vertaling. Toetst vier dingen:
##  A. i18n/nl.po: elke msgid heeft een msgstr, met dezelfde %-placeholders in dezelfde volgorde, en elke
##     letterlijke tekst in tr("…") / Language.t("…") in scripts/ en shared/ staat in de PO. Ook de
##     modus-, map- en streakuitleg en de tutorialstappen.
##  B. In het Engels: elke tekst op het home-, solo-, mp-, settings- (alle tabs), classes-, streaks-,
##     career- en clips-scherm, in een match (HUD, class picker, pauzemenu) is een msgid, past op een
##     msgid met placeholders, of is een naam die Engels blijft (map, modus, wapen, klasse, streak, toets).
##  C. In het Nederlands (nieuw opgebouwd): geen enkel stuk tekst is nog een Engelse msgid.
##  D. In het Nederlands valt elke zichtbare knop en elk label van het menu binnen het scherm.
## Op de oude code faalt dit: daar is geen i18n/nl.po en geen taalkeuze.

const PO := "res://i18n/nl.po"
## Blijft Engels (#432): namen en spelwoorden. Hoofdletterongevoelig.
const KEEP := [
	"GEVECHT", "SPEL", "GO", "FPS", "ESC", "v", "CTF", "LMG", "SMG", "Frag", "Frags", "Knife", "Knives",
	"Rifleman", "Breacher", "Sniper", "Runner", "Shank", "Forward+", "Mobile", "Compatibility",
	"Online", "Offline", "ms", "fps", "build", "Guide", "STYLE KING", "FINAL KILLCAM", "BEST TRICKSHOT",
]
## Toetsen en padknoppen: "Ctrl", "Mouse 4", "LS ↑", "D-pad →", "L3", "Kp Enter", "W".
const KEY_RE := "^(Ctrl|Shift|Alt|Space|Enter|Kp Enter|Tab|Back|Start|Esc|Escape|Backspace|Mouse [A-Za-z0-9 ]+|Wheel \\w+|[LR]S [↑↓←→]|D-pad [↑↓←→]|[LR][123TB]|[A-Z0-9]|F\\d+)$"
## Geen tekst: adressen, versies, fps.
const SKIP_RE := "^(\\d+\\.\\d+\\.\\d+\\.\\d+(:\\d+)?|v?\\d+\\.\\d+\\.\\d+|\\d+(st|nd|rd|th|de)|\\d+ fps|build .*)$"

var fail := 0
var _ids := {} ## msgid → msgstr
var _ci := {} ## lowercase msgid (en de stukken ervan) → true
var _patterns: Array[RegEx] = []
var _keep := {}
var _key_re := RegEx.create_from_string(KEY_RE)
var _skip_re := RegEx.create_from_string(SKIP_RE)
var _letter := RegEx.create_from_string("[A-Za-z]")
var _spec := RegEx.create_from_string("%[-+0-9.]*[a-zA-Z%]")
var _main: Node
var _reported := {}


func _ready() -> void:
	get_window().size = Vector2i(1280, 800)
	_build_keep()
	_check_po()
	TranslationServer.set_locale("en")
	var en := await _walk()
	for t in en:
		if not _covered(t):
			_fail_once("English text without a msgid: %s  (%s)" % [t.c_escape(), en[t]])
	_main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(Language.locale_for(0, "nl") == "nl" and Language.locale_for(0, "de") == "en", "System follows the OS, else en")
	_ok(Language.locale_for(1, "nl") == "en" and Language.locale_for(2, "en") == "nl", "English / Nederlands override the OS")
	_ok(Language.is_check_run() and TranslationServer.get_locale() == "en", "checks run in English")
	Game.set_language(2)
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	_ok(Game.language == 2 and int(cfg.get_value("profile", "language", -1)) == 2, "the language choice is saved")
	TranslationServer.set_locale("nl")
	_ok(TranslationServer.translate("SETTINGS") == "INSTELLINGEN", "SETTINGS reads INSTELLINGEN in nl")
	var nl := await _walk(true)
	var english_left := {}
	for id in _ids:
		if _ids[id] != id:
			english_left[id] = true
	var nl_strs := {}
	for id in _ids:
		nl_strs[_ids[id]] = true
	var en_pat: Array[RegEx] = []
	var nl_pat: Array[RegEx] = []
	for id in english_left:
		if "%" in id:
			en_pat.append(_pattern(id))
	for id in _ids:
		if "%" in _ids[id]:
			nl_pat.append(_pattern(_ids[id]))
			for p in _pieces(_ids[id]):
				if "%" in p:
					nl_pat.append(_pattern(p))
	for t in nl:
		var parts: Array[String] = [t]
		parts.append_array(_pieces(t))
		for piece in parts:
			if _key_re.search(piece) or nl_strs.has(piece) or _only_keys(piece):
				continue
			var english := english_left.has(piece)
			if not english and _any(en_pat, piece) and not _any(nl_pat, piece):
				english = true
			if english:
				_fail_once("still English in nl: %s  in %s  (%s)" % [piece.c_escape(), t.c_escape(), nl[t]])
	if OS.get_environment("I18N_DUMP") != "":
		for t in nl:
			print("NL  ", t.c_escape())
	_check_code_texts()
	Game.set_language(0)
	TranslationServer.set_locale("en")
	print("I18N CHECK: %s (%d fail, %d msgids, %d en texts, %d nl texts)" % [
		"OK" if fail == 0 else "FAIL", fail, _ids.size(), en.size(), nl.size()])
	get_tree().quit(1 if fail > 0 else 0)


func _ok(c: bool, what: String) -> void:
	if not c:
		fail += 1
		print("FAIL ", what)


func _fail_once(what: String) -> void:
	if _reported.has(what):
		return
	_reported[what] = true
	_ok(false, what)


# --- A: the PO itself -------------------------------------------------------------------------------

func _specs(s: String) -> Array:
	return _spec.search_all(s).map(func(m: RegExMatch) -> String: return m.get_string())


func _check_po() -> void:
	var tr := load(PO) as Translation
	_ok(tr != null, "i18n/nl.po loads as a Translation")
	if tr == null:
		return
	_ok(tr.locale == "nl", "nl.po locale is nl (have %s)" % tr.locale)
	_ok(Array(ProjectSettings.get_setting("internationalization/locale/translations", [])).has(PO),
		"project.godot lists i18n/nl.po")
	for id in tr.get_message_list():
		if id == "":
			continue
		var s := String(tr.get_message(id))
		_ids[id] = s
		_ok(s.strip_edges() != "", "msgstr empty: %s" % id.c_escape())
		_ok(_specs(id) == _specs(s), "placeholders differ: %s → %s" % [id.c_escape(), s.c_escape()])
		_ci[id.to_lower().strip_edges()] = true
		for p in _pieces(id):
			_ci[p.to_lower()] = true
		if "%" in id:
			_patterns.append(_pattern(id))
			for p in _pieces(id):
				if "%" in p:
					_patterns.append(_pattern(p))
	# Every literal tr("…") / Language.t("…") in the code.
	var call := RegEx.create_from_string("(?:\\btr|Language\\.t)\\(\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
	for f in _gd_files("res://scripts") + _gd_files("res://shared"):
		var src := FileAccess.get_file_as_string(f)
		for m in call.search_all(src):
			var lit := m.get_string(1).c_unescape()
			_ok(_ids.has(lit), "%s: tr(\"%s\") is not in nl.po" % [f.get_file(), lit.c_escape()])
	# Data texts that go through tr() as a variable.
	for h in Game.MODE_HINTS:
		_ok(_ids.has(h), "mode hint not in nl.po: %s" % h)
	for id in Maps.ORDER:
		_ok(_ids.has(str(Maps.info(id).blurb)), "map blurb not in nl.po: %s" % id)
	for d in Game.BOT_DIFFICULTY_IDS:
		_ok(_ids.has(String(d)), "bot difficulty not in nl.po: %s" % d)
	for pair in Game.REBIND_ACTIONS:
		_ok(_ids.has(pair[1]), "key label not in nl.po: %s" % pair[1])
	var tut = JSON.parse_string(FileAccess.get_file_as_string("res://data/trials/tutorial.json"))
	var steps: Array = []
	if tut is Dictionary:
		for line in tut.get("lines", []):
			steps += line.get("steps", [])
	_ok(not steps.is_empty(), "tutorial.json has steps to check")
	for st in steps:
		if st is Dictionary and str(st.get("tip", "")) != "":
			_ok(_ids.has(str(st.tip)), "tutorial tip not in nl.po: %s" % st.tip)
		if st is Dictionary and not _ids.has(str(st.get("title", ""))):
			_keep[str(st.get("title", "")).to_lower()] = true # techniek: blijft Engels


## #576: texts that no screen in the walk shows. Each reads differently in the two languages, and the English
## one holds no Dutch. Plus: a literal handed straight to a HUD message or the status line is a msgid, and one
## with placeholders goes through tr() first (the label cannot translate it any more after the %).
func _check_code_texts() -> void:
	var texts := func() -> Dictionary:
		var out := {
			"version dialog": VersionNotice.message("0.5.2", "0.5.3"),
			"version dialog, old server": VersionNotice.message("0.5.3", "0.5.2"),
			"version row": VersionNotice.row_text("0.5.2", "0.5.3"),
		}
		Game.flags = [Objective.make(Vector3.ZERO), Objective.make(Vector3.ZERO)]
		out["flag home"] = CTF.status_text(Game, 0)
		Objective.drop(Game.flags[0], Vector3.ZERO, 5.0)
		out["flag dropped"] = CTF.status_text(Game, 0)
		Objective.pick_up(Game.flags[0], 1)
		out["flag taken"] = CTF.status_text(Game, 0)
		Game.flags = []
		return out
	TranslationServer.set_locale("nl")
	var nl: Dictionary = texts.call()
	TranslationServer.set_locale("en")
	var en: Dictionary = texts.call()
	var dutch := RegEx.create_from_string("(?i)\\b(de|het|een|niet|je|jij|kan|vraag|elke)\\b")
	for k in en:
		_ok(en[k] != nl[k], "%s is the same in en and nl: %s" % [k, str(en[k]).c_escape()])
		_ok(dutch.search(str(en[k])) == null, "%s has Dutch in the English text: %s" % [k, str(en[k]).c_escape()])
	for t in Pickups.TYPES:
		_ok(_ids.has(str(Pickups.TYPES[t].label)), "pickup label not in nl.po: %s" % Pickups.TYPES[t].label)
	var direct := RegEx.create_from_string("(?:show_notice|show_los|show_toast|_set_status)\\(\\s*\"((?:[^\"\\\\]|\\\\.)*)\"\\s*(%?)")
	for f in _gd_files("res://scripts") + _gd_files("res://shared"):
		for m in direct.search_all(FileAccess.get_file_as_string(f)):
			var lit := m.get_string(1).c_unescape()
			_ok(_ids.has(lit) and m.get_string(2) == "", "%s shows \"%s\" without tr()" % [f.get_file(), lit.c_escape()])


func _gd_files(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out += _gd_files(dir.path_join(d))
	return out


## A key binding such as "R  ·  Back" or "V / Mouse 4  ·  LB".
func _only_keys(t: String) -> bool:
	for p in _pieces(t):
		if not _key_re.search(p):
			return false
	return true


func _any(pats: Array[RegEx], s: String) -> bool:
	for p in pats:
		if p.search(s):
			return true
	return false


func _pattern(id: String) -> RegEx:
	var out := ""
	var i := 0
	while i < id.length():
		var m := _spec.search(id, i)
		var end := id.length() if m == null else m.get_start()
		for c in id.substr(i, end - i):
			out += ("\\" + c) if "\\^$.|?*+()[]{}/".contains(c) else c
		if m == null:
			break
		var spec := m.get_string()
		if spec == "%%":
			out += "%"
		elif spec.ends_with("d"):
			out += "-?\\d[\\d ]*"
		elif spec.ends_with("f"):
			out += "-?[\\d.]+"
		else:
			out += ".*"
		i = m.get_end()
	return RegEx.create_from_string("(?is)^" + out.strip_edges() + "$")


# --- B/C: walking the UI ----------------------------------------------------------------------------

func _build_keep() -> void:
	for k in KEEP:
		_keep[k.to_lower()] = true
	for id in Maps.ORDER:
		_keep[Maps.display_name(id).to_lower()] = true
	for n in Game.MODE_NAMES + Game.MODE_SHORT_NAMES:
		_keep[n.to_lower()] = true
	for w in PlayerClasses.PRIMARIES + PlayerClasses.SECONDARIES + PlayerClasses.GRENADE_TYPES:
		_keep[Game.weapon_display_name(w).to_lower()] = true
	for d in StreakDefs.CATALOG:
		_keep[str(d.name).to_lower()] = true
	_keep[Game.player_name.to_lower()] = true
	for f in DirAccess.get_files_at("res://data/trials"):
		if f.ends_with(".json"):
			var j = JSON.parse_string(FileAccess.get_file_as_string("res://data/trials/" + f))
			if j is Dictionary:
				for k in ["name", "title"]:
					if j.has(k):
						_keep[str(j[k]).to_lower()] = true
				for k in j:
					if j[k] is Array:
						for e in j[k]:
							if e is Dictionary and e.has("name"):
								_keep[str(e.name).to_lower()] = true
								_keep[("%s · %s" % [j.get("map", ""), e.name]).to_lower()] = true


## The pieces a composite text is built from: lines, "  ·  " parts, wide gaps and " / ".
func _pieces(t: String) -> Array[String]:
	var out: Array[String] = []
	var re := RegEx.create_from_string("\\n|\\s+·\\s+|\\s{2,}| / |[\\[\\]()]")
	var last := 0
	for m in re.search_all(t):
		out.append(t.substr(last, m.get_start() - last).strip_edges())
		last = m.get_end()
	out.append(t.substr(last).strip_edges())
	return out.filter(func(p: String) -> bool: return p != "")


func _matches(s: String) -> bool:
	s = s.strip_edges()
	if s == "" or not _letter.search(s):
		return true
	var low := s.to_lower()
	if _ci.has(low) or _keep.has(low) or _key_re.search(s) or _skip_re.search(s):
		return true
	for p in _patterns:
		if p.search(s):
			return true
	# "3 KILLS", "0 / 13 kills", "12 bots", "1 · UAV": a number in front of a word that is covered.
	var bare := RegEx.create_from_string("^[\\d\\s.,/×+%·–-]+|[\\d\\s.,/×+%·–-]+$").sub(s, "", true).strip_edges()
	if bare != s:
		return _matches(bare)
	return false


func _covered(t: String) -> bool:
	if _matches(t):
		return true
	for line in t.split("\n"):
		if _matches(line):
			continue
		var parts := RegEx.create_from_string("\\s+·\\s+").sub(line, "\u0001", true).split("\u0001")
		for part in parts:
			if _matches(part):
				continue
			for p in _pieces(part):
				if not _matches(p):
					return false
	return true


func _shown(n: Node, s: String) -> String:
	return n.atr(s) if n.can_auto_translate() else s


func _collect(into: Dictionary) -> void:
	for n in _main.find_children("*", "", true, false):
		if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
			continue
		var t: Array[String] = []
		if n is Label:
			t.append(_shown(n, (n as Label).text))
		elif n is Button:
			t.append(_shown(n, (n as Button).text))
			if n is OptionButton:
				for i in (n as OptionButton).item_count:
					t.append(_shown(n, (n as OptionButton).get_item_text(i)))
		elif n is LineEdit:
			t.append(_shown(n, (n as LineEdit).placeholder_text))
		if n is Control and (n as Control).tooltip_text != "":
			t.append(_shown(n, (n as Control).tooltip_text))
		for s in t:
			var k := s.strip_edges()
			if k != "" and not into.has(k):
				into[k] = str(_main.get_path_to(n))


## D: in nl every visible menu button and label stays on the screen.
func _check_on_screen(screen: String) -> void:
	var vp := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(1.0)
	var menu := _main.get_node("CanvasLayer/Menu") as Control
	for n in menu.find_children("*", "", true, false):
		if not (n is Button or n is Label) or not (n as Control).is_visible_in_tree():
			continue
		var c := n as Control
		var in_scroll := false
		var p := c.get_parent()
		while p != null and p != menu:
			if p is ScrollContainer:
				in_scroll = true
				break
			p = p.get_parent()
		if in_scroll or c.size.x <= 0.0:
			continue
		var r := Rect2(c.global_position, c.size)
		if not vp.encloses(r):
			_fail_once("nl %s: %s off screen %s (%s)" % [screen, menu.get_path_to(c), r, _shown(c, c.get("text"))])


func _walk(nl := false) -> Dictionary:
	var texts := {}
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await get_tree().create_timer(1.2).timeout
	var menu = _main.get_node("CanvasLayer/Menu")
	for s in ["home", "solo", "mp", "settings", "classes", "streaks", "career", "clips", "home"]:
		menu.show_screen(s)
		await get_tree().create_timer(0.2).timeout
		_collect(texts)
		if nl:
			_check_on_screen(s)
	menu.show_screen("settings")
	for n in menu.find_children("*", "", true, false):
		if n.has_method("show_tab") and n.get("_bind_buttons") != null:
			for i in 6:
				n.show_tab(i)
				await get_tree().process_frame
				_collect(texts)
				if nl:
					_check_on_screen("settings tab %d" % i)
	menu.show_screen("career")
	menu.career_view.tab_button("challenges").pressed.emit()
	await get_tree().process_frame
	_collect(texts)
	menu.show_screen("home")
	Game.last_bots = 1
	Game.bot_count = 1
	menu.set_match_choice(&"townhouses", Game.MODE_FFA)
	menu.play_local_pressed.emit()
	for i in 100:
		await get_tree().create_timer(0.1).timeout
		if Game.player_for_peer(multiplayer.get_unique_id()) != null and Game._round_active:
			break
	await get_tree().create_timer(0.5).timeout
	_collect(texts)
	var pm = _main.get("pause_ui")
	_ok(pm != null, "the pause menu is there")
	if pm:
		pm.open()
		await get_tree().process_frame
		_collect(texts)
		pm.close()
	MainSessions.leave_to_menu(_main)
	await get_tree().process_frame
	return texts
