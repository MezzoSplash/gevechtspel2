class_name Language
extends RefCounted
## #432: de taal van de interface. Engels is de bron (de msgid's in de code), Nederlands staat in
## i18n/nl.po. Controls vertalen hun eigen tekst (auto-translate); tekst die in code wordt
## samengesteld gaat door tr(). Trickwoorden, wapen-, klasse-, map- en streaknamen en toetsnamen
## blijven Engels: die horen bij de stijl van het spel.
##
## Keuze in Settings: 0 = Systeem (de taal van het OS; Nederlands als dat nl is, anders Engels),
## 1 = English, 2 = Nederlands.
const NAMES := ["System", "English", "Nederlands"]
const CODES := ["", "en", "nl"]
## Talen waarvoor een vertaling bestaat. Een systeemtaal daarbuiten valt terug op Engels.
const SUPPORTED := ["en", "nl"]


## De locale voor een keuze. `os_lang` is OS.get_locale_language() (los meegegeven voor de check).
static func locale_for(choice: int, os_lang: String) -> String:
	var c := clampi(choice, 0, CODES.size() - 1)
	if c > 0:
		return CODES[c]
	return os_lang if SUPPORTED.has(os_lang) else "en"


## Draait dit proces een check uit tools/? Dan altijd Engels, wat er ook in settings.cfg staat: de
## checks vergelijken Engelse teksten. check_i18n en de *_nl-checks zetten zelf "nl".
static func is_check_run() -> bool:
	for a in OS.get_cmdline_args():
		if a.begins_with("res://tools/"):
			return true
	return false


static func apply(choice: int) -> void:
	var code := "en" if is_check_run() else locale_for(choice, OS.get_locale_language())
	if TranslationServer.get_locale() != code:
		TranslationServer.set_locale(code)


## tr() for static code (geen Node bij de hand). Zonder vertaling komt de tekst ongewijzigd terug.
static func t(s: String) -> String:
	return String(TranslationServer.translate(s))
