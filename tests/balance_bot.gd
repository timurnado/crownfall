class_name BalanceBot
extends RefCounted
## Plays a level headless with a simple scripted policy. Used by tests to prove
## levels are winnable (and losable), and by tools/balance_report.gd for tuning.

## plan: ordered list of [slot, tower_type]. After the plan is built the bot
## upgrades the cheapest affordable tower. `use_abilities` casts on the densest
## enemy cluster whenever ready.
static func play(sim: SimWorld, plan: Array, use_abilities := false, max_seconds := 1800.0) -> Dictionary:
	var dt := 1.0 / 30.0
	var next := 0
	var wave_lives := []
	var t := 0.0
	while (sim.state == SimWorld.STATE_BUILD or sim.state == SimWorld.STATE_WAVE) and t < max_seconds:
		# spend
		while next < plan.size() and sim.build_tower(int(plan[next][0]), plan[next][1]):
			next += 1
		if next >= plan.size():
			var best := -1
			var best_cost := 1 << 30
			for slot in sim.towers:
				if sim.towers[slot].can_upgrade() and sim.towers[slot].upgrade_cost() < best_cost:
					best_cost = sim.towers[slot].upgrade_cost()
					best = slot
			if best >= 0:
				sim.upgrade_tower(best)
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
## within tower range, filled with a fixed mix of tower types.
const AUTO_MIX := ["archer", "cannon", "archer", "ballista", "frost", "arcane", "venom", "archer", "ballista",
	"cannon", "arcane", "venom", "archer", "frost", "ballista", "cannon", "arcane", "archer"]

static func auto_plan(sim: SimWorld, reach := 11.0) -> Array:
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
	var plan := []
	for k in scored.size():
		plan.append([scored[k][1], AUTO_MIX[k % AUTO_MIX.size()]])
	return plan
