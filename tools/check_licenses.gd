extends Node
## #135: de licentie-administratie. Controleert wat er met een build meegaat: de notices, de
## exportfilters en de acht geluiden die hun herkomst kwijt waren en nu uit een script komen.
##
## Dit is een boekhoudcheck, geen klankcheck: of een geluid goed klinkt hoort een mens te beoordelen.

const SOUNDS := {
	"lmg_fire.wav": [0.4, 0.7],
	"slug_fire.wav": [0.8, 1.1],
	"reload.wav": [0.8, 2.1],
	"radar_standby.wav": [1.0, 1.7],
	"round_starting.wav": [1.2, 2.1],
	"land.wav": [0.08, 0.25],
	"slide.wav": [0.3, 0.7],
	"round_start.wav": [2.0, 3.1],
}

const NOTICES := [
	"Godot Engine", "Permission is hereby granted", "discord-rich-presence-godot",
	"Piper", "Kenney", "Free Firearm Sound Library", "CC0",
]

var fail := 0


func _ready() -> void:
	_check_licenses()
	_check_export()
	_check_sounds()
	print("LICENSES CHECK: %s (%d fail)" % ["OK" if fail == 0 else "FAIL", fail])
	get_tree().quit(1 if fail > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if not cond:
		fail += 1
		print("FAIL ", what)


func _check_licenses() -> void:
	var f := FileAccess.open("res://LICENSES.txt", FileAccess.READ)
	_ok(f != null, "LICENSES.txt bestaat")
	if f == null:
		return
	var text := f.get_as_text()
	for needle in NOTICES:
		_ok(text.contains(needle), "LICENSES.txt noemt %s" % needle)
	_ok(text.contains("MIT"), "LICENSES.txt noemt de MIT-licentie")


func _check_export() -> void:
	var cfg := ConfigFile.new()
	_ok(cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg leest")
	for preset in ["preset.0", "preset.1"]:
		var excl := String(cfg.get_value(preset, "exclude_filter", ""))
		var incl := String(cfg.get_value(preset, "include_filter", ""))
		_ok(excl.contains("docs/*"), "%s houdt docs/ buiten de build (%s)" % [preset, excl])
		_ok(excl.contains("tools/*"), "%s houdt tools/ buiten de build (%s)" % [preset, excl])
		_ok(incl.contains("LICENSES.txt"), "%s stuurt LICENSES.txt mee (%s)" % [preset, incl])


func _check_sounds() -> void:
	var gen := FileAccess.get_file_as_string("res://tools/gen_unknown_sfx.py")
	for name in SOUNDS:
		var path := "res://assets/sounds/%s" % name
		var f := FileAccess.open(path, FileAccess.READ)
		_ok(f != null, "%s bestaat" % name)
		if f == null:
			continue
		f.seek(22)
		var channels := f.get_16()
		var rate := f.get_32()
		f.seek(40)
		var data_bytes := f.get_32()
		_ok(channels == 1, "%s is mono (%d kanalen)" % [name, channels])
		_ok(rate == 44100, "%s is 44,1 kHz (%d)" % [name, rate])
		var dur := float(data_bytes / 2) / float(maxi(rate, 1))
		var want: Array = SOUNDS[name]
		_ok(dur >= float(want[0]) and dur <= float(want[1]),
			"%s duurt %.2f s (verwacht %.2f-%.2f)" % [name, dur, float(want[0]), float(want[1])])
		_ok(gen.contains(name), "%s komt uit tools/gen_unknown_sfx.py" % name)
