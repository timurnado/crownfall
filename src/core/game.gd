extends Node
## Autoload: owns loaded game data, the save file and localisation.

signal locale_changed

const LOCALES := ["en", "tr"]

var db: Dictionary
var save: SaveGame
var current_level := "greenvale_01"


func _ready() -> void:
	db = DataLoader.load_all()
	for problem in DataLoader.validate(db):
		push_error("DATA: " + problem)
	save = SaveGame.new()
	save.load_file()
	for code in LOCALES:
		var tr := Translation.new()
		tr.locale = code
		var table := DataLoader.load_json("res://data/locale/%s.json" % code)
		for key in table:
			tr.add_message(key, table[key])
		TranslationServer.add_translation(tr)
	var loc: String = save.data.settings.locale
	if loc.is_empty():
		loc = "tr" if OS.get_locale_language() == "tr" else "en"
	set_locale(loc)


func set_locale(code: String) -> void:
	TranslationServer.set_locale(code)
	save.data.settings.locale = code
	locale_changed.emit()


func toggle_locale() -> void:
	set_locale("tr" if TranslationServer.get_locale().begins_with("en") else "en")
	save.save_file()
