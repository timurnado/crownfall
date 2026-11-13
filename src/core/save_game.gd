class_name SaveGame
extends RefCounted
## Versioned JSON save with atomic write and a backup copy, so a crash or a
## corrupt file never wipes progress.

const VERSION := 1

var path: String
var data: Dictionary = {}


func _init(save_path := "user://save.json") -> void:
	path = save_path
	data = _defaults()


static func _defaults() -> Dictionary:
	return {"version": VERSION, "levels": {}, "settings": {"locale": "", "sfx": 1.0, "music": 0.7, "speed": 1, "quality": ""}, "seen_hints": {}, "seen_enemies": {}}


func load_file() -> void:
	var loaded := _read(path)
	if loaded.is_empty():
		loaded = _read(path + ".bak")
	data = _defaults()
	if not loaded.is_empty():
		_merge(data, _migrate(loaded))


func save_file() -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Save failed: cannot open %s (%s)" % [tmp, FileAccess.get_open_error()])
		return false
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	var dir := DirAccess.open(path.get_base_dir())
	if FileAccess.file_exists(path):
		dir.copy(path, path + ".bak")
	return dir.rename(tmp, path) == OK


func record_result(level_id: String, stars: int) -> void:
	var entry: Dictionary = data.levels.get(level_id, {"stars": 0, "wins": 0})
	entry.stars = maxi(int(entry.stars), stars)
	entry.wins = int(entry.wins) + 1
	data.levels[level_id] = entry
	save_file()


func stars_for(level_id: String) -> int:
	return int(data.levels.get(level_id, {}).get("stars", 0))


func reset_progress() -> void:
	data.levels = {}
	save_file()


static func _read(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var json := JSON.new()
	var parsed: Variant = json.data if json.parse(FileAccess.get_file_as_string(p)) == OK else null
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("version"):
		push_warning("Save file unreadable, ignoring: %s" % p)
		return {}
	return parsed


static func _migrate(d: Dictionary) -> Dictionary:
	# Future save versions upgrade step by step here.
	d.version = VERSION
	return d


static func _merge(base: Dictionary, over: Dictionary) -> void:
	for k in over:
		if base.has(k) and typeof(base[k]) == TYPE_DICTIONARY and typeof(over[k]) == TYPE_DICTIONARY and k != "levels":
			_merge(base[k], over[k])
		else:
			base[k] = over[k]
