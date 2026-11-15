class_name DataLoader
extends RefCounted
## Loads and validates the JSON game data. Validation failures are returned as
## a list of human-readable problems so bad data is caught by tests, not players.

const DATA_DIR := "res://data/"


static func load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Data file missing or empty: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Data file is not a JSON object: %s" % path)
		return {}
	var d: Dictionary = parsed
	d.erase("_doc")
	return d


static func load_all() -> Dictionary:
	var db := {
		"towers": load_json(DATA_DIR + "towers.json"),
		"enemies": load_json(DATA_DIR + "enemies.json"),
		"abilities": load_json(DATA_DIR + "abilities.json"),
		"economy": load_json(DATA_DIR + "economy.json"),
		"campaign": load_json(DATA_DIR + "campaign.json"),
		"perks": load_json(DATA_DIR + "perks.json"),
		"achievements": load_json(DATA_DIR + "achievements.json"),
		"daily": load_json(DATA_DIR + "daily.json"),
		"levels": {},
	}
	for region in db.campaign.get("regions", []):
		for id in region.get("levels", []):
			db.levels[id] = load_json(DATA_DIR + "levels/%s.json" % id)
	return db


static func new_sim(db: Dictionary, level_id: String, rng_seed := 1) -> SimWorld:
	return SimWorld.new(db.levels[level_id], db.towers, db.enemies, db.abilities, db.economy, rng_seed)


static func validate(db: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	const ACH_TYPES := ["win", "flawless", "no_abilities", "wave_kills", "kill", "all_towers", "all_branches", "region_stars", "region_won", "total_kills", "gold"]
	var region_ids: Array = db.get("campaign", {}).get("regions", []).map(func(r): return r.id)
	for id in db.get("daily", {}).get("modifiers", {}):
		var m: Dictionary = db.daily.modifiers[id]
		for k in m:
			if k not in DailyChallenge.KEYS and k not in ["name_key", "desc_key"]:
				errs.append("daily modifier %s: unknown key %s" % [id, k])
	for id in db.get("achievements", {}):
		if id.begins_with("_"):
			continue
		var a: Dictionary = db.achievements[id]
		if a.get("type", "") not in ACH_TYPES:
			errs.append("achievement %s: unknown type %s" % [id, a.get("type", "")])
		if not a.has("name_key") or not a.has("desc_key"):
			errs.append("achievement %s: needs name_key and desc_key" % id)
		if a.get("type", "") == "kill" and not db.enemies.has(a.get("enemy", "")):
			errs.append("achievement %s: unknown enemy" % id)
		if str(a.get("type", "")).begins_with("region") and a.get("region", "") not in region_ids:
			errs.append("achievement %s: unknown region" % id)
	for id in db.towers:
		var t: Dictionary = db.towers[id]
		# Three tiers: either three levels, or two levels and a choice of branches for the third.
		var branches: Dictionary = t.get("branches", {})
		var want := 2 if not branches.is_empty() else 3
		if t.get("levels", []).size() != want:
			errs.append("tower %s: expected %d levels" % [id, want])
		if not branches.is_empty() and branches.size() != 2:
			errs.append("tower %s: expected two branches" % id)
		var blocks: Array = t.get("levels", []).duplicate()
		blocks.append_array(branches.values())
		for lv in blocks:
			for key in ["cost", "damage", "range", "cooldown", "projectile_speed"]:
				if not lv.has(key):
					errs.append("tower %s: level missing %s" % [id, key])
		for bid in branches:
			for key in ["name_key", "desc_key"]:
				if not branches[bid].has(key):
					errs.append("tower %s branch %s: missing %s" % [id, bid, key])
		if t.get("damage_type", "") not in ["physical", "magic", "poison"]:
			errs.append("tower %s: bad damage_type" % id)
	for id in db.enemies:
		var e: Dictionary = db.enemies[id]
		for key in ["health", "speed", "armor", "magic_resist", "reward", "leak", "radius"]:
			if not e.has(key):
				errs.append("enemy %s: missing %s" % [id, key])
		if e.has("quench"):
			for key in ["per_hit", "duration", "floor", "nova_duration"]:
				if not e.quench.has(key):
					errs.append("enemy %s: quench missing %s" % [id, key])
			if float(e.quench.get("floor", 0.0)) > float(e.armor):
				errs.append("enemy %s: quench floor above its armour" % id)
		if e.has("split"):
			var sp: Dictionary = e.split
			if not db.enemies.has(sp.get("spawn", "")) or not db.enemies.get(sp.get("spawn", ""), {}).get("minion", false):
				errs.append("enemy %s: split spawn must be a minion enemy" % id)
			var prev := 1.0
			for f in sp.get("at", []):
				if float(f) <= 0.0 or float(f) >= prev:
					errs.append("enemy %s: split thresholds must fall between 1 and 0" % id)
				prev = float(f)
			if int(sp.get("count", 0)) <= 0:
				errs.append("enemy %s: split count must be > 0" % id)
			if sp.has("aura"):
				for key in ["radius", "factor", "duration"]:
					if not sp.aura.has(key):
						errs.append("enemy %s: split aura missing %s" % [id, key])
		# Flying boss rules (the Ancient Dragon): wavy flight, breath, one landing.
		if e.has("flight"):
			if not e.get("flying", false):
				errs.append("enemy %s: flight needs a flying enemy" % id)
			if float(e.flight.get("amplitude", -1.0)) < 0.0 or float(e.flight.get("wavelength", 0.0)) <= 0.0:
				errs.append("enemy %s: flight needs amplitude >= 0 and wavelength > 0" % id)
		if e.has("breath"):
			for key in ["interval", "range", "duration"]:
				if float(e.breath.get(key, 0.0)) <= 0.0:
					errs.append("enemy %s: breath missing %s" % [id, key])
		if e.has("landing"):
			if not e.get("flying", false):
				errs.append("enemy %s: only flyers land" % id)
			var at := float(e.landing.get("at", 0.0))
			if at <= 0.0 or at >= 1.0:
				errs.append("enemy %s: landing at must be between 0 and 1" % id)
			if float(e.landing.get("duration", 0.0)) <= 0.0 or float(e.landing.get("damage_taken", 0.0)) < 1.0:
				errs.append("enemy %s: landing needs duration > 0 and damage_taken >= 1" % id)
		if not (0.0 <= float(e.get("fire_resist", 0.0)) and float(e.get("fire_resist", 0.0)) <= 1.0):
			errs.append("enemy %s: fire_resist must be 0..1" % id)
	# Crown Shard perks stay small: at most 15 % of the leanest level's start gold,
	# 20 % off cooldowns, +20 % sell refund.
	var min_gold := INF
	for id in db.levels:
		min_gold = minf(min_gold, float(db.levels[id].get("start_gold", INF)))
	var caps := {"start_gold": min_gold * 0.15, "ability_cooldown": 0.2, "sell_refund": 0.2}
	for id in db.get("perks", {}):
		var pk: Dictionary = db.perks[id]
		if not caps.has(pk.get("stat", "")):
			errs.append("perk %s: unknown stat" % id)
			continue
		var last := 0.0
		for r in pk.get("ranks", []):
			if int(r.cost) <= 0 or float(r.value) <= last:
				errs.append("perk %s: ranks must cost > 0 and grow" % id)
			last = float(r.value)
		if last > caps[pk.stat] + 0.0001:
			errs.append("perk %s: %.2f exceeds the cap %.2f" % [id, last, caps[pk.stat]])
	for id in db.levels:
		var lv: Dictionary = db.levels[id]
		if lv.is_empty():
			errs.append("level %s: failed to load" % id)
			continue
		for tid in lv.towers:
			if not db.towers.has(tid):
				errs.append("level %s: unknown tower %s" % [id, tid])
		for i in lv.waves.size():
			for g in lv.waves[i].groups:
				if not db.enemies.has(g.enemy):
					errs.append("level %s wave %d: unknown enemy %s" % [id, i + 1, g.enemy])
				if db.enemies.get(g.enemy, {}).get("minion", false):
					errs.append("level %s wave %d: %s only appears through a split" % [id, i + 1, g.enemy])
		var world: Dictionary = lv.get("world", {})
		if not WorldBuilder.TIMES.has(world.get("time", "day")):
			errs.append("level %s: unknown time of day %s" % [id, world.time])
		if float(world.get("clouds", 0.0)) < 0.0 or float(world.get("clouds", 0.0)) > WorldBuilder.MAX_CLOUDS:
			errs.append("level %s: clouds %.2f outside 0..%.1f" % [id, float(world.clouds), WorldBuilder.MAX_CLOUDS])
		if lv.get("mode", "") == "open_field":
			errs.append_array(_validate_field(id, lv, db))
			continue
		var routes := {}
		for rid in lv.routes:
			routes[rid] = SimRoute.new(rid, lv.routes[rid].points, lv.routes[rid].get("air", false), true)
		for i in lv.waves.size():
			for g in lv.waves[i].groups:
				if not routes.has(g.route):
					errs.append("level %s wave %d: unknown route %s" % [id, i + 1, g.route])
				elif float(g.get("start", 0.0)) < 0.0 or float(g.get("start", 0.0)) >= routes[g.route].length:
					errs.append("level %s wave %d: start outside route %s" % [id, i + 1, g.route])
				elif db.enemies.has(g.enemy) and db.enemies[g.enemy].has("flight") and not routes[g.route].is_air:
					errs.append("level %s wave %d: %s must fly an air route (not %s)" % [id, i + 1, g.enemy, g.route])
				elif db.enemies.has(g.enemy) and routes[g.route].is_air != bool(db.enemies[g.enemy].get("flying", false)):
					errs.append("level %s wave %d: %s on mismatched route %s" % [id, i + 1, g.enemy, g.route])
		# Build slots must never sit on a ground route, the river, or each other.
		var river: SimRoute = SimRoute.new("river", lv.world.river, false, true) if lv.world.has("river") else null
		for a in lv.build_slots.size():
			var p := Vector2(lv.build_slots[a][0], lv.build_slots[a][1])
			for rid in routes:
				if not routes[rid].is_air and routes[rid].distance_to_point(p) < 3.5:
					errs.append("level %s: slot %d too close to route %s" % [id, a, rid])
			if river and river.distance_to_point(p) < 5.0:
				errs.append("level %s: slot %d too close to river" % [id, a])
			for b in range(a + 1, lv.build_slots.size()):
				if p.distance_to(Vector2(lv.build_slots[b][0], lv.build_slots[b][1])) < 5.0:
					errs.append("level %s: slots %d and %d overlap" % [id, a, b])
	return errs


## Open-field level checks: a whole grid of ~tower-sized cells, spawns on it
## with an entry outside, goals on it, rocks only inside, and a way through.
static func _validate_field(id: String, lv: Dictionary, db: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	var f: Dictionary = lv.get("field", {})
	for key in ["rect", "cell", "gate", "spawns", "goals"]:
		if not f.has(key):
			errs.append("level %s: field missing %s" % [id, key])
	if not errs.is_empty():
		return errs
	var cell := float(f.cell)
	if cell < 3.0 or cell > 4.5:
		errs.append("level %s: field cell %.1f m is not tower-sized (3-4.5)" % [id, cell])
	var w := (float(f.rect[2]) - float(f.rect[0])) / cell
	var h := (float(f.rect[3]) - float(f.rect[1])) / cell
	if absf(w - roundf(w)) > 0.01 or absf(h - roundf(h)) > 0.01 or w < 4 or h < 4:
		errs.append("level %s: field rect is not a whole grid of cells" % id)
		return errs
	var cols := roundi(w)
	var rows := roundi(h)
	var cells := []
	for sid in f.spawns:
		cells.append_array(f.spawns[sid].get("cells", []))
		if f.spawns[sid].get("cells", []).is_empty() or not f.spawns[sid].has("entry"):
			errs.append("level %s: spawn %s needs cells and an entry" % [id, sid])
	cells.append_array(f.goals)
	cells.append_array(f.get("blocked", []))
	cells.append_array(f.get("fords", []))
	for c in cells:
		if int(c[0]) < 0 or int(c[1]) < 0 or int(c[0]) >= cols or int(c[1]) >= rows:
			errs.append("level %s: field cell %s off the grid" % [id, c])
	if not errs.is_empty():
		return errs
	var ff := FlowField.new(f)
	if not ff.still_open(-1, []):
		errs.append("level %s: a spawn has no way to the gate" % id)
	for b in f.get("blocked", []):
		var i := ff.index(int(b[0]), int(b[1]))
		for sid in ff.spawns:
			if i in ff.spawns[sid].cells:
				errs.append("level %s: spawn cell %s is blocked" % [id, b])
		if i in ff.goals:
			errs.append("level %s: goal cell %s is blocked" % [id, b])
	for fd in f.get("fords", []):
		if ff.blocked[ff.index(int(fd[0]), int(fd[1]))] != 0:
			errs.append("level %s: ford %s is also blocked" % [id, fd])
	for b in f.get("blocked", []):
		if b.size() > 2 and b[2] not in ["shrub", "water", "wall", "ruin"]:
			errs.append("level %s: unknown obstacle kind %s" % [id, b[2]])
	for sid in ff.spawns:
		if ff.contains(ff.spawns[sid].entry):
			errs.append("level %s: spawn %s entry must lie outside the field (in the forest)" % [id, sid])
	if ff.contains(ff.gate):
		errs.append("level %s: the gate must lie outside the field" % id)
	for i in lv.waves.size():
		for g in lv.waves[i].groups:
			if not f.spawns.has(g.get("route", "")):
				errs.append("level %s wave %d: unknown spawn %s" % [id, i + 1, g.get("route", "")])
			if g.has("start"):
				errs.append("level %s wave %d: open-field groups start at their spawn" % [id, i + 1])
	return errs
