class_name SaveGame
extends RefCounted
## Versioned JSON save with atomic write and a backup copy, so a crash or a
## corrupt file never wipes progress.

const VERSION := 4

var path: String
var data: Dictionary = {}


func _init(save_path := "user://save.json") -> void:
	path = save_path
	data = _defaults()


static func _defaults() -> Dictionary:
	return {"version": VERSION, "levels": {}, "settings": {"locale": "", "sfx": 1.0, "music": 0.7, "speed": 1, "quality": ""}, "seen_hints": {}, "seen_enemies": {}, "perks": {},
		"achievements": {}, "stats": _empty_stats(), "daily": _empty_daily()}


## Daily challenge (DailyChallenge): shards won there (one a day at most), the
## date of the last one, and every date a challenge was won.
static func _empty_daily() -> Dictionary:
	return {"shards": 0, "last": "", "wins": 0}


## Lifetime counters behind achievements (Achievements): kills, and the tower
## types and tier-3 branches ("archer:volley") ever built.
static func _empty_stats() -> Dictionary:
	return {"kills": 0, "built": {}, "branches": {}}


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


## The first level of the campaign `order` is always open; each later one opens
## when the previous is won. A level already won stays open even if new levels
## were put in front of it later (the two meadow levels before Greenvale 1), so
## old saves keep every level they had reached.
func is_open(order: Array, level_id: String) -> bool:
	var i := order.find(level_id)
	return i == 0 or (i > 0 and (stars_for(order[i - 1]) > 0 or stars_for(level_id) > 0))


func reset_progress() -> void:
	data.levels = {}
	data.perks = {}
	save_file()


# ------------------------------------------------------------- Crown Shards
# One shard per best star on each level, so replaying for a better result pays
# out once. Spending is stored as perk ranks; refunding is always free.

func shards_earned() -> int:
	var n := int(data.get("daily", {}).get("shards", 0))
	for id in data.levels:
		n += int(data.levels[id].get("stars", 0))
	return n


## A daily challenge was won on `date`: true (and one more shard) the first
## time that day, false after.
func record_daily(date: String) -> bool:
	var d: Dictionary = data.daily
	d.wins = int(d.wins) + 1
	var first := String(d.last) != date
	if first:
		d.shards = int(d.shards) + 1
		d.last = date
	save_file()
	return first


func daily_claimed(date: String) -> bool:
	return date != "" and String(data.daily.last) == date


func shards_spent(perk_defs: Dictionary) -> int:
	var n := 0
	for id in data.perks:
		if perk_defs.has(id):
			var steps: Array = perk_defs[id].ranks
			for i in mini(int(data.perks[id]), steps.size()):
				n += int(steps[i].cost)
	return n


func shards_free(perk_defs: Dictionary) -> int:
	return shards_earned() - shards_spent(perk_defs)


func perk_rank(id: String) -> int:
	return int(data.perks.get(id, 0))


func can_buy_perk(id: String, perk_defs: Dictionary) -> bool:
	if not perk_defs.has(id):
		return false
	var r := perk_rank(id)
	var steps: Array = perk_defs[id].ranks
	return r < steps.size() and shards_free(perk_defs) >= int(steps[r].cost)


func buy_perk(id: String, perk_defs: Dictionary) -> bool:
	if not can_buy_perk(id, perk_defs):
		return false
	data.perks[id] = perk_rank(id) + 1
	save_file()
	return true


func refund_perks() -> void:
	data.perks = {}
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
	# Each step upgrades one version; progress (levels, settings) is never dropped.
	if int(d.get("version", 1)) < 2:
		d["perks"] = {}  # v2: Crown Shard upgrades; shards themselves derive from stars
	if int(d.get("version", 1)) < 3:
		d["achievements"] = {}  # v3: achievements and their lifetime counters
		d["stats"] = _empty_stats()
	if int(d.get("version", 1)) < 4:
		d["daily"] = _empty_daily()  # v4: daily challenge shards
	d.version = VERSION
	return d


static func _merge(base: Dictionary, over: Dictionary) -> void:
	for k in over:
		if base.has(k) and typeof(base[k]) == TYPE_DICTIONARY and typeof(over[k]) == TYPE_DICTIONARY and k != "levels":
			_merge(base[k], over[k])
		else:
			base[k] = over[k]
