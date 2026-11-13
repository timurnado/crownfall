extends Node
## Autoload: owns loaded game data, the save file and localisation.

signal locale_changed

const LOCALES := ["en", "tr"]
const QUALITIES := ["low", "medium", "high"]

var db: Dictionary
var save: SaveGame
var current_level := "greenvale_01"
var music: Music
var _ui_sfx: AudioStreamPlayer


func _ready() -> void:
	music = Music.new()
	add_child(music)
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
	var q: String = save.data.settings.get("quality", "")
	if q.is_empty():
		q = "medium" if OS.has_feature("mobile") else "high"
	set_quality(q)


## Applies a graphics preset. World density changes on the next scene load.
func set_quality(q: String) -> void:
	if q not in QUALITIES:
		q = "high"
	save.data.settings.quality = q
	WorldBuilder.quality = q
	get_viewport().msaa_3d = Viewport.MSAA_2X if q == "high" else Viewport.MSAA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size(1024 if q == "low" else 2048, true)


## Short UI click, playable from any screen.
func sfx_tap() -> void:
	if _ui_sfx == null:
		_ui_sfx = AudioStreamPlayer.new()
		add_child(_ui_sfx)
		var path := "res://assets/audio/sfx/ui_tap.ogg"
		if ResourceLoader.exists(path):
			_ui_sfx.stream = load(path)
	if _ui_sfx.stream:
		_ui_sfx.volume_db = linear_to_db(maxf(float(save.data.settings.sfx), 0.0001)) - 4.0
		_ui_sfx.play()


func set_locale(code: String) -> void:
	TranslationServer.set_locale(code)
	save.data.settings.locale = code
	locale_changed.emit()


func toggle_locale() -> void:
	set_locale("tr" if TranslationServer.get_locale().begins_with("en") else "en")
	save.save_file()
