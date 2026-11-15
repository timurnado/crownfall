class_name BalanceBot
extends RefCounted
## Plays a level headless with a simple scripted policy. Used by tests to prove
## levels are winnable (and losable), and by tools/balance_report.gd for tuning.

## plan: ordered list of [slot, tower_type]. After the plan is built the bot
## upgrades the cheapest affordable tower. `use_abilities` casts on the densest
## enemy cluster whenever ready. `branches` picks the tier-3 branch per tower
## type (tower id -> branch id); towers not listed take their first branch.
## `until` (optional): checked every tick, stops the game early when it returns
## true (tools/tour_scene.gd stops mid-wave to take a screenshot).
static func play(sim: SimWorld, plan: Array, use_abilities := false, max_seconds := 1800.0, branches := {}, until := Callable()) -> Dictionary:
	var dt := 1.0 / 30.0
	var next := 0
	var wave_lives := []
	var t := 0.0
	while (sim.state == SimWorld.STATE_BUILD or sim.state == SimWorld.STATE_WAVE) and t < max_seconds:
		if until.is_valid() and until.call():
			break
		# spend
		while next < plan.size():
			if plan[next][1] not in sim.level.towers:
				next += 1  # not unlocked on this level: skip the step
			elif sim.build_tower(int(plan[next][0]), plan[next][1]):
				next += 1
			else:
				break
		if next >= plan.size():
			var best := -1
			var best_cost := 1 << 30
			for slot in sim.towers:
				var tw: SimTower = sim.towers[slot]
				var br := branch_for(tw, branches)
				if tw.can_upgrade() and tw.upgrade_cost(br) < best_cost:
					best_cost = tw.upgrade_cost(br)
					best = slot
			if best >= 0:
				sim.upgrade_tower(best, branch_for(sim.towers[best], branches))
		if sim.state == SimWorld.STATE_BUILD:
			wave_lives.append(sim.lives)
			sim.start_wave()
		if use_abilities and not sim.enemies.is_empty():
			var lead: SimEnemy = sim.enemies[0]
			for e in sim.enemies:
				if e.progress() > lead.progress():
					lead = e
			if lead.progress() > 0.45:
				sim.cast_ability("meteor", lead.pos)
				sim.cast_ability("frost_nova", lead.pos)
			if lead.progress() > 0.85:
				sim.cast_ability("barrier", lead.pos)
		sim.step(dt)
		sim.events.clear()
		t += dt
	return {"state": sim.state, "lives": sim.lives, "stars": sim.stars(), "wave": sim.wave_index + 1,
		"time": t, "gold": sim.gold, "kills": sim.stats.kills, "wave_lives": wave_lives}

static func branch_for(tw: SimTower, branches: Dictionary) -> String:
	if not tw.needs_branch():
		return ""
	return String(branches.get(tw.type_id, tw.branch_ids()[0]))


## Mixed defence a thoughtful new player could find: archers early, a cannon at
## the junction, frost + ballista for armour, arcane for shields, venom for trolls.
const PLAN_MIXED := [
	[16, "archer"], [11, "archer"], [14, "arcane"], [17, "archer"], [12, "cannon"], [10, "ballista"],
	[15, "frost"], [9, "venom"], [8, "cannon"], [13, "ballista"], [7, "archer"], [6, "arcane"],
	[5, "venom"], [4, "archer"], [2, "ballista"], [3, "cannon"],
]
const PLAN_ARCHERS_ONLY := [
	[16, "archer"], [11, "archer"], [12, "archer"], [17, "archer"], [10, "archer"], [9, "archer"], [15, "archer"],
	[14, "archer"], [8, "archer"], [13, "archer"], [7, "archer"], [6, "archer"], [5, "archer"], [4, "archer"],
]


## A generic plan for any level: the build slots that cover the most road
## within tower range, filled with a fixed mix of the level's unlocked tower types.
const AUTO_MIX := ["archer", "cannon", "archer", "ballista", "frost", "arcane", "venom", "archer", "ballista",
	"cannon", "arcane", "venom", "archer", "frost", "ballista", "cannon", "arcane", "archer"]

## Other sensible mixes a player might settle on: heavy hitters against armour
## and shields, or area damage and slows against swarms.
const MIX_ARMOR := ["archer", "ballista", "arcane", "cannon", "ballista", "venom", "frost", "arcane", "ballista",
	"archer", "venom", "arcane", "ballista", "cannon", "frost", "archer", "arcane", "ballista"]
const MIX_SWARM := ["archer", "cannon", "frost", "cannon", "archer", "venom", "arcane", "cannon", "ballista",
	"archer", "frost", "cannon", "venom", "archer", "arcane", "cannon", "ballista", "frost"]


## One number per strategy for comparisons: lives left with abilities plus lives
## left without; a loss counts the fraction of waves survived instead.
static func score(db: Dictionary, level_id: String, plan_for: Callable, branches := {}) -> float:
	var total := 0.0
	for abilities in [true, false]:
		var sim := DataLoader.new_sim(db, level_id)
		var r := play(sim, plan_for.call(sim), abilities, 1800.0, branches)
		total += float(r.lives) if r.state == SimWorld.STATE_VICTORY else float(r.wave - 1) / sim.wave_count()
	return total


## The best-covering slots with one tower type everywhere.
static func mono_plan(sim: SimWorld, tower_id: String) -> Array:
	var plan := []
	for step in auto_plan(sim):
		plan.append([step[0], tower_id])
	return plan


static func auto_plan(sim: SimWorld, reach := 11.0, mix_order: Array = AUTO_MIX) -> Array:
	if sim.maze:
		var cells := maze_cells(sim, reach)
		var mixed := mix_order.filter(func(id): return id in sim.level.towers)
		var out := []
		for k in cells.size():
			out.append([cells[k], mixed[k % mixed.size()]])
		return out
	var pts: Array[Vector2] = []
	for id in sim.routes:
		var r: SimRoute = sim.routes[id]
		if r.is_air:
			continue
		var d := 0.0
		while d < r.length:
			pts.append(r.position_at(d))
			d += 1.0
	var scored := []
	for i in sim.slots.size():
		var n := 0
		for p in pts:
			if p.distance_to(sim.slots[i]) <= reach:
				n += 1
		scored.append([n, i])
	scored.sort_custom(func(a, b): return a[0] > b[0])
	var mix := mix_order.filter(func(id): return id in sim.level.towers)
	var plan := []
	for k in scored.size():
		plan.append([scored[k][1], mix[k % mix.size()]])
	return plan


## Open field: where to build, in order. Greedy: each tower goes on the legal
## cell that lengthens the enemies' walk the most and covers the most of the
## current walk within `reach` (score = metres of path in reach + 3 x metres
## added). Cached per level, since only the tower types change between plans.
static var _maze_cache := {}
const MAZE_TOWERS := 26
const MAZE_LENGTH_WEIGHT := 3.0

static func maze_cells(sim: SimWorld, reach := 11.0) -> Array:
	var key := "%s|%.1f" % [sim.level.id, reach]
	if _maze_cache.has(key):
		return _maze_cache[key]
	var ff := FlowField.new(sim.level.field)
	var cells := []
	for k in MAZE_TOWERS:
		var pts: Array[Vector2] = []
		var on_path := {}
		for id in ff.spawns:
			var sc: Array = ff.spawns[id].cells
			for c in ff.cells_from(sc[sc.size() / 2]):
				on_path[c] = true
			var r := ff.spawn_route(id)
			var d := 0.0
			while d < r.length:
				var p := r.position_at(d)
				if ff.contains(p):
					pts.append(p)
				d += 1.0
		var cur := ff.total_path()
		var best := -1
		var best_score := -INF
		for c in ff.size():
			if not ff.buildable(c):
				continue
			var centre := ff.centre(c)
			var cover := 0
			for p in pts:
				if p.distance_to(centre) <= reach:
					cover += 1
			if cover == 0:
				continue
			# Only a cell on the current shortest walk can lengthen it (or cut it off).
			var added := 0.0
			if on_path.has(c):
				if not ff.still_open(c, []):
					continue
				added = ff.total_path(c) - cur
			var score := cover + MAZE_LENGTH_WEIGHT * added
			if score > best_score:
				best_score = score
				best = c
		if best < 0:
			break
		ff.set_tower(best, true)
		cells.append(best)
	_maze_cache[key] = cells
	return cells
