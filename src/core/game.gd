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
	_apply_display()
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


## Phones get a larger UI so buttons are ~44 pt and text stays readable;
## tablets and desktops keep the 1280x720 design size. Mobile runs capped at 60 fps.
## Desktop testing: `-- ui_scale=1.7 safe=64,0,64,20` simulates an iPhone.
func _apply_display() -> void:
	var scale := 1.0
	if OS.has_feature("mobile"):
		Engine.max_fps = 60
		var px := Vector2(DisplayServer.screen_get_size())
		var dpi := float(maxi(DisplayServer.screen_get_dpi(), 1))
		var short_inches := minf(px.x, px.y) / dpi
		scale = clampf(4.4 / short_inches, 1.0, 1.7)
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() != 2:
			continue
		if kv[0] == "ui_scale":
			scale = float(kv[1])
		elif kv[0] == "safe":
			var v := kv[1].split(",")
			UiKit.debug_insets = Vector4(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	get_tree().root.content_scale_factor = scale


## Campaign order, flattened across regions.
## Today's daily challenge ({date, level, modifier}), or {} before the first win.
func daily_today() -> Dictionary:
	return DailyChallenge.pick(DailyChallenge.today(), DailyChallenge.won_levels(save, level_order()), db.get("daily", {}).get("modifiers", {}))


func level_order() -> Array:
	var out := []
	for region in db.campaign.regions:
		out.append_array(region.levels)
	return out


## See SaveGame.is_open.
func is_unlocked(level_id: String) -> bool:
	return save.is_open(level_order(), level_id)


func next_level(level_id: String) -> String:
	var order := level_order()
	var i := order.find(level_id)
	return order[i + 1] if i >= 0 and i + 1 < order.size() else ""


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
