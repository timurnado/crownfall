class_name Achievements
extends RefCounted
## Local achievements (data/achievements.json). A battle feeds every sim event to
## on_event(); it returns the ids unlocked by that event so the HUD can toast them.
## Unlocks and lifetime counters (kills, tower types and branches ever built)
## live in the save, so progress carries across battles. No network, no platform
## service: purely a reward layer over play.

var defs: Dictionary
var save: SaveGame
var regions: Array  # campaign regions, for region_* goals
var _wave_kills := 0
var _used_ability := false
var _level_id := ""
var tower_defs: Dictionary = {}  # set by the battle (or a test) for all_towers / all_branches


func _init(achievement_defs: Dictionary, save_game: SaveGame, campaign_regions: Array) -> void:
	defs = achievement_defs
	save = save_game
	regions = campaign_regions


func begin_battle(level_id: String) -> void:
	_level_id = level_id
	_wave_kills = 0
	_used_ability = false


func unlocked(id: String) -> bool:
	return save.data.achievements.has(id)


func unlocked_count() -> int:
	var n := 0
	for id in defs:
		if not id.begins_with("_") and unlocked(id):
			n += 1
	return n


## Progress towards a counting goal as [have, need] (need 0 = not a counting goal).
func progress(id: String) -> Array:
	var d: Dictionary = defs[id]
	var st: Dictionary = save.data.stats
	match d.type:
		"total_kills": return [mini(int(st.kills), int(d.count)), int(d.count)]
		"all_towers": return [st.built.size(), _tower_ids().size()]
		"all_branches": return [st.branches.size(), _branch_ids().size()]
	return [0, 0]


func _tower_ids() -> Array:
	return tower_defs.keys()


func _branch_ids() -> Array:
	var out := []
	for id in tower_defs:
		for b in tower_defs[id].get("branches", {}):
			out.append("%s:%s" % [id, b])
	return out


func on_event(ev: Dictionary, sim: SimWorld) -> Array:
	var st: Dictionary = save.data.stats
	var dirty := false
	match ev.t:
		"wave_start":
			_wave_kills = 0
		"ability":
			_used_ability = true
		"death":
			_wave_kills += 1
			st.kills = int(st.kills) + 1
			dirty = true
		"tower_built":
			var t: SimTower = sim.towers.get(ev.slot)
			if t and not st.built.has(t.type_id):
				st.built[t.type_id] = true
				dirty = true
		"tower_upgraded":
			var t: SimTower = sim.towers.get(ev.slot)
			if t and str(ev.get("branch", "")) != "":
				var key := "%s:%s" % [t.type_id, ev.branch]
				if not st.branches.has(key):
					st.branches[key] = true
					dirty = true
	var got := []
	for id in defs:
		if id.begins_with("_") or unlocked(id):
			continue
		if _met(defs[id], ev, sim):
			save.data.achievements[id] = int(Time.get_unix_time_from_system())
			got.append(id)
	if not got.is_empty() or (dirty and ev.t != "death"):
		save.save_file()
	return got


## Saves the lifetime kill counter (deaths are not written one by one).
func end_battle() -> void:
	save.save_file()


func _met(d: Dictionary, ev: Dictionary, sim: SimWorld) -> bool:
	var st: Dictionary = save.data.stats
	match d.type:
		"win": return ev.t == "victory"
		"flawless": return ev.t == "victory" and sim.lives >= sim.max_lives
		"no_abilities": return ev.t == "victory" and not _used_ability
		"wave_kills": return ev.t == "death" and _wave_kills >= int(d.count)
		"kill": return ev.t == "death" and ev.get("type", "") == d.enemy
		"all_towers": return not tower_defs.is_empty() and ev.t == "tower_built" and _tower_ids().all(func(id): return st.built.has(id))
		"all_branches": return not tower_defs.is_empty() and ev.t == "tower_upgraded" and _branch_ids().all(func(id): return st.branches.has(id))
		"total_kills": return ev.t == "death" and int(st.kills) >= int(d.count)
		"gold": return sim.gold >= int(d.count)
		"region_stars", "region_won":
			# checked after the result is recorded, so this level's stars count
			if ev.t != "victory":
				return false
			for r in regions:
				if r.id != d.region or r.levels.is_empty():
					continue
				var need := int(d.get("stars", 1))
				return r.levels.all(func(lid): return lid == _level_id and int(ev.get("stars", 0)) >= need or save.stars_for(lid) >= need)
			return false
	return false
