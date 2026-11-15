class_name DailyChallenge
extends RefCounted
## Daily challenge: the date seeds one level the player has already won and one
## modifier (data/daily.json). Pure functions, no Game autoload, so tests and
## tools use them headless. Winning pays one Crown Shard a day at most
## (SaveGame.record_daily).

const KEYS := ["enemy_speed", "enemy_health", "enemy_count", "reward", "start_gold", "lives", "abilities"]


## Today's date on this device, "YYYY-MM-DD" (the local calendar day).
static func today() -> String:
	return Time.get_date_string_from_system()


## Stable across runs and platforms for the same date string.
static func seed_for(date: String) -> int:
	var h := 2166136261
	for b in date.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h


## {level, modifier} for `date`, or {} while `won_levels` is empty. The level
## comes from the levels already won (in campaign order), so a challenge never
## shows a level the player has not reached.
static func pick(date: String, won_levels: Array, modifiers: Dictionary) -> Dictionary:
	if won_levels.is_empty() or modifiers.is_empty():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_for(date)
	var mods := modifiers.keys()
	mods.sort()
	return {"date": date, "level": won_levels[rng.randi() % won_levels.size()], "modifier": mods[rng.randi() % mods.size()]}


## Copies of the level and enemy definitions with the modifier applied.
static func apply(level: Dictionary, enemies: Dictionary, mod: Dictionary) -> Dictionary:
	var lv: Dictionary = level.duplicate(true)
	var en: Dictionary = enemies.duplicate(true)
	if mod.has("start_gold"):
		lv.start_gold = int(round(float(lv.start_gold) * float(mod.start_gold)))
	if mod.has("lives"):
		lv.lives = int(mod.lives)
	if not mod.get("abilities", true):
		lv.abilities = []
	if mod.has("enemy_count"):
		for w in lv.waves:
			for g in w.groups:
				if int(g.count) > 1:
					g.count = maxi(1, int(round(int(g.count) * float(mod.enemy_count))))
	for id in en:
		var e: Variant = en[id]
		if typeof(e) != TYPE_DICTIONARY:
			continue
		if mod.has("enemy_health"):
			e.health = float(e.health) * float(mod.enemy_health)
		if mod.has("enemy_speed"):
			e.speed = float(e.speed) * float(mod.enemy_speed)
		if mod.has("reward") and e.has("reward"):
			e.reward = int(round(float(e.reward) * float(mod.reward)))
	return {"level": lv, "enemies": en}


## A SimWorld for a pick from `pick` (db as DataLoader.load_all returns it).
static func new_sim(db: Dictionary, challenge: Dictionary, rng_seed := 1) -> SimWorld:
	var mod: Dictionary = db.daily.modifiers[challenge.modifier]
	var d := apply(db.levels[challenge.level], db.enemies, mod)
	return SimWorld.new(d.level, db.towers, d.enemies, db.abilities, db.economy, rng_seed)


## The levels with at least one star, in campaign order.
static func won_levels(save: SaveGame, order: Array) -> Array:
	return order.filter(func(id): return save.stars_for(id) > 0)
