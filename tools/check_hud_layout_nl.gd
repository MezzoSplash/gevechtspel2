extends "res://tools/check_hud_layout.gd"
## #432: dezelfde check, met de interface in het Nederlands. Nederlandse teksten zijn vaak langer
## (INSTELLINGEN, AFSLUITEN, DAGELIJKSE TRIAL); hier blijkt of ze nog passen.


func _ready() -> void:
	TranslationServer.set_locale("nl")
	await super()
