extends TestBase
## The Ancient Dragon (Antik Ejderha), Frostpeak boss: a wavy flight straight
## for the gate (road and maze ignored), a frost breath that silences a tower,
## and one landing at half health when ground towers can hit it.

const BOSS := "ancient_dragon"


func _def() -> Dictionary:
	return db().enemies[BOSS]


func test_flies_a_wavy_line_over_the_air_route() -> void:
	var sim := mini_sim()
	var e := sim.spawn_enemy(BOSS, "air", 0.0)
	check(e.flying, "the dragon flies")
	var amp := float(_def().flight.amplitude)
	var lo := 0.0
	var hi := 0.0
	var d := 0.0
	while d < e.route.length:
		e.dist = d
		sim._place(e)
		var off := e.pos.y  # the air route runs along the x axis, so y is the sideways offset
		lo = minf(lo, off)
		hi = maxf(hi, off)
		check(absf(off) <= amp + 0.001, "within the amplitude at %.0f m (%.2f)" % [d, off])
		d += 0.5
	check(hi > amp * 0.5 and lo < -amp * 0.5, "swings to both sides (%.1f .. %.1f)" % [lo, hi])
	e.dist = 0.0
	sim._place(e)
	near(e.pos.y, 0.0, "starts on the route's start", 0.01)
	e.dist = e.route.length - 0.01
	sim._place(e)
	near(e.pos.y, 0.0, "arrives at the gate, not beside it", 0.05)


func test_ignores_the_maze_on_open_fields() -> void:
	var sim := DataLoader.new_sim(db(), "frostpeak_02")
	sim.gold = 100000
	var spawn: String = sim.maze.spawns.keys()[0]
	var e := sim.spawn_enemy(BOSS, spawn, 0.0)
	check(e.route == sim.air_routes[spawn], "straight air route, not the flow field")
	var length := e.route.length
	var built := 0
	for slot in sim.slots.size():
		if built >= 12:
			break
		if sim.build_tower(slot, "archer"):
			built += 1
	check(built > 0, "built a maze")
	check(e.route == sim.air_routes[spawn] and is_equal_approx(e.route.length, length), "the maze does not reroute it")


func test_breath_freezes_the_nearest_tower_for_a_while() -> void:
	var sim := mini_sim()
	var br: Dictionary = _def().breath
	sim.build_tower(0, "archer")  # (10, 4)
	sim.build_tower(1, "archer")  # (20, 4)
	var e := sim.spawn_enemy(BOSS, "air", 19.0)
	e.skill_timer = 0.0
	sim.step(1.0 / 30.0)
	var ev := sim.events.filter(func(x): return x.t == "breath")
	eq(ev.size(), 1, "one breath")
	eq(int(ev[0].slot), 1, "at the nearest tower")
	var t: SimTower = sim.towers[1]
	near(t.freeze_time, float(br.duration), "frozen for the breath's duration", 0.05)
	near(e.skill_timer, float(br.interval), "next breath after the interval", 0.05)
	# A frozen tower does not shoot; it thaws on time.
	sim.events.clear()
	var goblin := sim.spawn_enemy("goblin_runner", "r", 20.0)
	goblin.freeze_time = 99.0
	t.cooldown = 0.0
	run(sim, float(br.duration) - 0.2)
	check(not sim.events.any(func(x): return x.t == "shot" and x.slot == 1), "silent while frozen")
	run(sim, 0.4)
	near(t.freeze_time, 0.0, "thawed")
	check(sim.events.any(func(x): return x.t == "shot" and x.slot == 1), "shoots again once thawed")


func test_breath_needs_a_tower_in_range() -> void:
	var sim := mini_sim()
	sim.build_tower(2, "archer")  # (30, 4)
	var e := sim.spawn_enemy(BOSS, "air", 0.0)
	e.skill_timer = 0.0
	sim.step(1.0 / 30.0)
	check(not sim.events.any(func(x): return x.t == "breath"), "no tower within range: no breath")
	check(e.skill_timer < float(_def().breath.interval), "tries again soon")


func test_lands_once_at_half_health() -> void:
	var sim := mini_sim()
	var ld: Dictionary = _def().landing
	var e := sim.spawn_enemy(BOSS, "air", 20.0)
	sim.damage_enemy(e, e.max_health * (1.0 - float(ld.at)) - 10.0, "true")  # no resistance applies
	sim.step(1.0 / 30.0)
	check(e.flying, "still flying above half")
	sim.damage_enemy(e, 20.0, "true")
	sim.step(1.0 / 30.0)
	check(not e.flying, "landed below half")
	check(sim.events.any(func(x): return x.t == "land"), "land event")
	var at := e.dist
	run(sim, float(ld.duration) - 0.5)
	near(e.dist, at, "does not move while on the ground")
	check(not e.flying, "still down")
	run(sim, 0.7)
	check(e.flying, "takes off again")
	check(sim.events.any(func(x): return x.t == "take_off"), "take-off event")
	run(sim, 1.0)
	check(e.dist > at, "flies on")
	sim.damage_enemy(e, e.max_health * 0.2, "magic")
	run(sim, 0.5)
	check(e.flying, "lands only once")


func test_ground_towers_hit_it_only_while_it_is_down() -> void:
	var sim := mini_sim()
	sim.build_tower(1, "cannon")  # (20, 4), cannot hit flyers
	var e := sim.spawn_enemy(BOSS, "air", 20.0)
	e.freeze_time = 99.0  # hold it in range
	e.skill_timer = 99.0
	var hp := e.health
	run(sim, 3.0)
	near(e.health, hp, "a cannon cannot hit it in the air")
	e.health = e.max_health * float(_def().landing.at) - 1.0
	e.freeze_time = 0.0
	run(sim, 0.1)
	check(not e.flying, "landed")
	hp = e.health
	run(sim, 3.0)
	check(e.health < hp, "the cannon hits it on the ground")


func test_takes_more_damage_on_the_ground() -> void:
	var sim := mini_sim()
	var e := sim.spawn_enemy(BOSS, "air", 20.0)
	var hp := e.health
	sim.damage_enemy(e, 100.0, "magic")
	var air_hit := hp - e.health
	e.health = e.max_health * float(_def().landing.at) - 1.0
	sim.step(1.0 / 30.0)
	hp = e.health
	sim.damage_enemy(e, 100.0, "magic")
	near(hp - e.health, air_hit * float(_def().landing.damage_taken), "landed: %.0f %% damage" % (float(_def().landing.damage_taken) * 100.0))


func test_data_is_checked() -> void:
	var bad := db().duplicate(true)
	bad.enemies[BOSS].erase("flying")
	bad.enemies[BOSS].breath.erase("duration")
	bad.enemies[BOSS].landing.at = 1.5
	var errs := "\n".join(DataLoader.validate(bad))
	check("flight needs a flying enemy" in errs, "flight without flying")
	check("breath missing duration" in errs, "breath keys")
	check("landing at must be" in errs, "landing threshold")
	bad = db().duplicate(true)
	for g in bad.levels.frostpeak_03.waves[-1].groups:
		if g.enemy == BOSS:
			g.route = "north"
	check("must fly an air route" in "\n".join(DataLoader.validate(bad)), "a flyer boss on a road route is an error")


func test_frostpeak_03_ends_on_the_dragon() -> void:
	var last: Dictionary = db().levels.frostpeak_03.waves[-1]
	check(last.get("boss", false), "last wave is the boss wave")
	check(last.groups.any(func(g): return g.enemy == BOSS), "the dragon leads it")


func test_boss_level_winnable_and_losable() -> void:
	var sim := DataLoader.new_sim(db(), "frostpeak_03")
	var won := BalanceBot.play(sim, BalanceBot.auto_plan(sim), true)
	eq(won.state, SimWorld.STATE_VICTORY, "auto plan with abilities wins (%s)" % [won.wave_lives])
	check(sim.stats.has("boss_progress"), "the dragon was shot down")
	var lost := BalanceBot.play(DataLoader.new_sim(db(), "frostpeak_03"), [], false)
	eq(lost.state, SimWorld.STATE_DEFEAT, "no defence loses")


func test_the_landing_is_the_window_to_bring_it_down() -> void:
	# The same build with the landing rule taken out: no ground tower ever hits
	# the dragon, so it flies further before it falls (or gets through).
	var with_landing := DataLoader.new_sim(db(), "frostpeak_03")
	BalanceBot.play(with_landing, BalanceBot.auto_plan(with_landing), true)
	var db2 := db().duplicate(true)
	db2.enemies[BOSS].erase("landing")
	var never := DataLoader.new_sim(db2, "frostpeak_03")
	BalanceBot.play(never, BalanceBot.auto_plan(never), true)
	var a := float(with_landing.stats.get("boss_progress", 1.0))
	var b := float(never.stats.get("boss_progress", 1.0))
	check(b - a >= 0.05, "landing brings it down earlier: %.0f %% vs %.0f %% of its route" % [a * 100.0, b * 100.0])


func test_lands_on_a_clear_spot() -> void:
	# Road level: on the nearest road (kept clear of houses, trees and towers).
	var sim := DataLoader.new_sim(db(), "frostpeak_03")
	var e := sim.spawn_enemy(BOSS, "air", 0.0)
	e.dist = e.route.length * 0.4
	sim._place(e)
	e.health = e.max_health * float(_def().landing.at) - 1.0
	sim.step(1.0 / 30.0)
	check(not e.flying, "landed")
	var road := INF
	for id in sim.routes:
		if not sim.routes[id].is_air:
			road = minf(road, sim.routes[id].distance_to_point(e.pos))
	check(road < 0.05, "on a road (%.2f m off)" % road)
	# Open field: on a cell with no tower or rock.
	var open := DataLoader.new_sim(db(), "frostpeak_02")
	open.gold = 100000
	var spawn: String = open.maze.spawns.keys()[0]
	var d := open.spawn_enemy(BOSS, spawn, 0.0)
	d.dist = d.route.length * 0.5
	open._place(d)
	var under := open.maze.cell_at(d.pos)
	open.build_tower(under, "archer")
	d.health = d.max_health * float(_def().landing.at) - 1.0
	open.step(1.0 / 30.0)
	var cell := open.maze.cell_at(d.pos)
	check(not d.flying and cell >= 0 and open.maze.is_free(cell), "on a free cell (%d)" % cell)
