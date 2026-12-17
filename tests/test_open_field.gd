extends TestBase
## Open-field (maze) levels: towers on any meadow cell shape the enemies' path
## (FlowField), the path can never be closed, walkers reroute smoothly, flyers
## ignore the maze, and the four meadow levels open the campaign.

const MEADOWS := ["greenvale_meadow_01", "greenvale_meadow_02", "greenvale_meadow_03", "greenvale_meadow_04"]


## A small open field for rule tests: 10 x 6 cells, west spawn, east gate.
func field_sim(waves := [], gold := 100000) -> SimWorld:
	var level := {
		"id": "test_field", "mode": "open_field", "start_gold": gold, "lives": 50, "towers": db().towers.keys(),
		"abilities": db().abilities.keys(),
		"field": {"rect": [0, 0, 35, 21], "cell": 3.5, "gate": [42, 10.5],
			"spawns": {"w": {"cells": [[0, 2], [0, 3]], "entry": [-8, 10.5]}}, "goals": [[9, 2], [9, 3]],
			"blocked": [[4, 0]]},
		"waves": waves if not waves.is_empty() else [{"groups": [{"enemy": "goblin_runner", "count": 1, "interval": 1, "route": "w"}]}],
	}
	return SimWorld.new(level, db().towers, db().enemies, db().abilities, db().economy, 1)


func _silence(sim: SimWorld) -> void:
	for slot in sim.towers:
		sim.towers[slot].cooldown = 1e9


func test_meadow_levels_validate_and_open_the_campaign() -> void:
	var errs := DataLoader.validate(db())
	check(errs.is_empty(), "data valid: %s" % [errs])
	var greenvale: Array = db().campaign.regions[0].levels
	eq(greenvale.slice(0, MEADOWS.size()), MEADOWS, "the meadows open Greenvale")
	eq(greenvale[MEADOWS.size()], "greenvale_01", "the road levels follow")
	for id in MEADOWS:
		var lv: Dictionary = db().levels[id]
		eq(lv.mode, "open_field", "%s is an open field" % id)
		near(float(lv.field.cell), 3.5, "%s cell size" % id, 0.6)
	eq(db().levels[MEADOWS[0]].waves.size(), 8, "first meadow: 8 waves")
	eq(db().levels[MEADOWS[0]].field.spawns.size(), 1, "first meadow: one spawn")
	eq(db().levels[MEADOWS[1]].waves.size(), 10, "second meadow: 10 waves")
	check(db().levels[MEADOWS[1]].field.spawns.size() == 2 or db().levels[MEADOWS[1]].field.get("blocked", []).size() >= 6, "second meadow: two spawns or obstacles")
	eq(db().levels[MEADOWS[2]].waves.size(), 10, "third meadow: 10 waves")
	check(not db().levels[MEADOWS[2]].field.get("fords", []).is_empty(), "third meadow: a creek with fords")
	eq(db().levels[MEADOWS[3]].waves.size(), 10, "fourth meadow: 10 waves")
	eq(db().levels[MEADOWS[3]].field.spawns.size(), 2, "fourth meadow: two entrances")


func test_every_cell_is_a_slot_and_rocks_spawns_and_gates_are_not_buildable() -> void:
	var sim := field_sim()
	eq(sim.slots.size(), 60, "10 x 6 cells")
	near(sim.slots[sim.maze.index(2, 1)].x, 8.75, "cell centre x")
	eq(sim.block_reason(sim.maze.index(4, 0)), "fixed", "rock")
	eq(sim.block_reason(sim.maze.index(0, 2)), "fixed", "spawn cell")
	eq(sim.block_reason(sim.maze.index(9, 3)), "fixed", "gate cell")
	check(sim.build_tower(sim.maze.index(5, 0), "archer"), "an open cell takes a tower")
	check(not sim.build_tower(sim.maze.index(5, 0), "archer"), "but only one")


func test_the_path_can_never_be_closed() -> void:
	# A wall across the field: every cell of column 6 but one. The last gap is refused.
	var sim := field_sim()
	for r in range(1, 6):
		check(sim.build_tower(sim.maze.index(6, r), "archer"), "wall cell %d" % r)
	var gap := sim.maze.index(6, 0)
	eq(sim.block_reason(gap), "path", "closing the last gap")
	check(not sim.build_tower(gap, "archer"), "refused")
	check(sim.maze.still_open(-1, []), "spawns still reach the gate")


func test_random_builds_never_close_the_path() -> void:
	var rng := RandomNumberGenerator.new()
	for level_id in MEADOWS + ["test"]:
		rng.seed = 99
		var sim := field_sim() if level_id == "test" else DataLoader.new_sim(db(), level_id)
		sim.gold = 1 << 30
		var refused := 0
		for k in 3000:
			var slot := rng.randi() % sim.slots.size()
			if rng.randf() < 0.15 and sim.towers.has(slot):
				sim.sell_tower(slot)
				continue
			var had := sim.towers.has(slot)
			var reason := sim.block_reason(slot)
			var built := sim.build_tower(slot, "archer")
			eq(built, reason == "" and not had, "%s: build agrees with block_reason (%s)" % [level_id, reason])
			if reason == "path":
				refused += 1
				check(not built, "%s: a closing tower is refused" % level_id)
			check(sim.maze.still_open(-1, []), "%s: open after attempt %d" % [level_id, k])
			if not fails.is_empty():
				return
		check(refused > 0, "%s: some attempts would have closed the path (%d)" % [level_id, refused])
		for id in sim.maze.spawns:
			check(sim.routes[id].length < INF and sim.routes[id].points[-1] == sim.maze.gate, "%s: %s still walks to the gate" % [level_id, id])


func test_selling_reopens_the_path() -> void:
	var sim := field_sim()
	var before := sim.maze.total_path()
	for r in range(1, 6):
		sim.build_tower(sim.maze.index(6, r), "archer")
	var walled := sim.maze.total_path()
	check(walled > before, "the wall lengthens the walk (%.1f -> %.1f)" % [before, walled])
	var gap := sim.maze.index(6, 0)
	eq(sim.block_reason(gap), "path", "gap cannot be closed")
	check(sim.sell_tower(sim.maze.index(6, 3)), "sell a wall tower")
	near(sim.maze.total_path(), before, "the straight walk is back", 0.01)
	eq(sim.block_reason(gap), "", "now the old gap may be built")
	check(sim.build_tower(gap, "archer"), "and it is")


func test_no_tower_on_an_enemy() -> void:
	var sim := field_sim()
	sim.start_wave()
	run(sim, 4.0)
	eq(sim.enemies.size(), 1, "one walker")
	var e := sim.enemies[0]
	var under := sim.maze.cell_at(e.pos)
	eq(sim.block_reason(under), "occupied", "its cell")
	check(not sim.build_tower(under, "archer"), "refused")


func test_walkers_reroute_without_sticking_or_jumping() -> void:
	# Towers go up (and are sold) in front of a crowd mid-wave; nobody stops,
	# jumps or gets lost, and every enemy reaches the gate (towers hold fire).
	var sim := field_sim([{"groups": [{"enemy": "goblin_runner", "count": 12, "interval": 0.5, "route": "w"},
		{"enemy": "orc_guard", "count": 6, "interval": 1.0, "route": "w"}]}])
	sim.start_wave()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var last := {}
	var still := {}
	var max_jump := 0.0
	var leaks := 0
	var changes := 0
	for tick in 30 * 240:
		if tick % 15 == 0 and tick < 30 * 60:  # a minute of changes, then let them walk
			var slot := rng.randi() % sim.slots.size()
			if sim.towers.has(slot):
				changes += int(sim.sell_tower(slot))
			else:
				changes += int(sim.build_tower(slot, "archer"))
		_silence(sim)
		sim.step(1.0 / 30.0)
		for ev in sim.events:
			if ev.t == "leak":
				leaks += 1
		sim.events.clear()
		for e in sim.enemies:
			if last.has(e.uid):
				var step := e.pos.distance_to(last[e.uid])
				var allowed := float(e.def.speed) * (1.0 + e.haste) / 30.0 + 0.05
				max_jump = maxf(max_jump, step - allowed)
				still[e.uid] = still.get(e.uid, 0) + 1 if step < 0.001 else 0
				check(still[e.uid] < 30, "enemy %d stuck at %s" % [e.uid, e.pos])
			last[e.uid] = e.pos
			check(e.route.length < INF, "enemy %d has a way" % e.uid)
		if sim.state != SimWorld.STATE_WAVE:
			break
		if not fails.is_empty():
			return
	check(changes > 20, "the maze changed mid-wave (%d times)" % changes)
	check(max_jump <= 0.0, "no enemy moved faster than it walks (worst excess %.3f m)" % max_jump)
	eq(leaks, 18, "every enemy reached the gate")
	eq(sim.state, SimWorld.STATE_VICTORY, "the wave ended")


func test_progress_keeps_counting_through_reroutes() -> void:
	var sim := field_sim()
	sim.start_wave()
	run(sim, 3.0)
	var e := sim.enemies[0]
	var d := e.dist
	var p := e.progress()
	sim.build_tower(sim.maze.index(4, 2), "archer")
	sim.build_tower(sim.maze.index(4, 3), "archer")
	near(e.dist, d, "walked distance kept")
	check(e.route.length > d, "route continues ahead")
	check(e.progress() <= p + 0.001, "a longer way ahead lowers progress (%.3f -> %.3f)" % [p, e.progress()])
	near(e.centre().distance_to(e.route.position_at(e.dist)), 0.0, "rerouted from where it stood")


func test_flyers_ignore_the_maze() -> void:
	var sim := field_sim([{"groups": [{"enemy": "harpy", "count": 1, "interval": 1, "route": "w"}]}])
	for r in range(0, 5):
		sim.build_tower(sim.maze.index(5, r), "cannon")  # cannons cannot hit air
	sim.start_wave()
	run(sim, 0.1)
	var h := sim.enemies[0]
	check(h.route.is_air, "flies its own route")
	eq(h.route.points.size(), 2, "a straight line")
	eq(h.route.points[0], sim.maze.spawns.w.entry, "from the forest entry")
	eq(h.route.points[1], sim.maze.gate, "to the gate")
	sim.build_tower(sim.maze.index(2, 0), "cannon")
	eq(h.route.points.size(), 2, "untouched by a new tower")
	var t := 0.0
	while sim.enemies.size() > 0 and t < 60.0:
		sim.step(1.0 / 30.0)
		t += 1.0 / 30.0
	near(t, h.route.length / float(h.def.speed), "flies straight there", 0.2)


func test_bot_maze_plan_lengthens_the_walk_legally() -> void:
	for id in MEADOWS:
		var sim := DataLoader.new_sim(db(), id)
		var cells := BalanceBot.maze_cells(sim)
		var ff := FlowField.new(sim.level.field)
		var before := ff.total_path()
		for c in cells:
			check(ff.buildable(c) and ff.still_open(c, []), "%s: plan cell %d legal" % [id, c])
			ff.set_tower(c, true)
		check(ff.total_path() > before * 1.3, "%s: the maze lengthens the walk (%.0f -> %.0f m)" % [id, before, ff.total_path()])


func test_meadows_are_won_by_the_bot_and_lost_without_defence() -> void:
	for id in MEADOWS:
		var sim := DataLoader.new_sim(db(), id)
		var won := BalanceBot.play(sim, BalanceBot.auto_plan(sim), false)
		eq(won.state, SimWorld.STATE_VICTORY, "%s: maze plan without abilities wins (%s)" % [id, won.wave_lives])
		var lost := BalanceBot.play(DataLoader.new_sim(db(), id), [], false)
		eq(lost.state, SimWorld.STATE_DEFEAT, "%s: no defence loses" % id)


func test_old_saves_keep_their_levels_open() -> void:
	# A save from before the meadows: Greenvale 1-3 won. Its stars stay, its levels
	# stay open (and the next one), the meadows are there to play from the start.
	var p := "user://test_meadow_migrate.json"
	for f in [p, p + ".bak"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 3, "levels": {"greenvale_01": {"stars": 3, "wins": 1}, "greenvale_02": {"stars": 2, "wins": 1},
		"greenvale_03": {"stars": 1, "wins": 2}}, "settings": {"locale": "tr"}, "perks": {"war_chest": 1}, "achievements": {}, "stats": {"kills": 10, "built": {}, "branches": {}}}))
	f.close()
	var s := SaveGame.new(p)
	s.load_file()
	var order := []
	for region in db().campaign.regions:
		order.append_array(region.levels)
	eq(s.stars_for("greenvale_01") + s.stars_for("greenvale_02") + s.stars_for("greenvale_03"), 6, "stars kept")
	eq(s.shards_earned(), 6, "shards kept")
	for id in ["greenvale_meadow_01", "greenvale_01", "greenvale_02", "greenvale_03", "greenvale_04"]:
		check(s.is_open(order, id), "%s open" % id)
	check(not s.is_open(order, "greenvale_meadow_02"), "second meadow waits for the first")
	check(not s.is_open(order, "greenvale_05"), "greenvale 5 still locked")
	# A new player starts on the first meadow.
	var fresh := SaveGame.new("user://test_meadow_fresh.json")
	check(fresh.is_open(order, order[0]) and order[0] == "greenvale_meadow_01", "new players start on the meadow")
	check(not fresh.is_open(order, "greenvale_01"), "and reach Greenvale 1 after the meadows")
	fresh.record_result("greenvale_meadow_01", 2)
	fresh.record_result("greenvale_meadow_02", 1)
	check(fresh.is_open(order, "greenvale_meadow_03"), "the third meadow opens after the second")
	check(not fresh.is_open(order, "greenvale_01"), "Greenvale 1 still waits")
	fresh.record_result("greenvale_meadow_03", 1)
	check(fresh.is_open(order, "greenvale_meadow_04"), "the fourth meadow opens after the third")
	fresh.record_result("greenvale_meadow_04", 1)
	check(fresh.is_open(order, "greenvale_01"), "Greenvale 1 opens after the fourth meadow")


## A field with a wall in the middle: going round it above or below is exactly
## as long. `spawns`: the entrances (west, and south-west with two).
func fork_sim(two_entrances := false) -> SimWorld:
	var spawns := {"w": {"cells": [[0, 3], [0, 4]], "entry": [-8, 14.0]}}
	if two_entrances:
		spawns["s"] = {"cells": [[2, 8]], "entry": [8.75, 38.0]}
	var level := {
		"id": "test_fork", "mode": "open_field", "start_gold": 100000, "lives": 50, "towers": db().towers.keys(),
		"abilities": db().abilities.keys(),
		"field": {"rect": [0, 0, 42, 31.5], "cell": 3.5, "gate": [49, 14.0],
			"spawns": spawns, "goals": [[11, 3], [11, 4]],
			"blocked": [[5, 2], [5, 3], [5, 4], [5, 5], [6, 2], [6, 3], [6, 4], [6, 5]]},
		"waves": [{"groups": [{"enemy": "goblin_runner", "count": 8, "interval": 0.6, "route": "w"},
			{"enemy": "orc_guard", "count": 4, "interval": 1.0, "route": "s" if two_entrances else "w"}]}],
	}
	return SimWorld.new(level, db().towers, db().enemies, db().abilities, db().economy, 1)


static func _dist_to_line(p: Vector2, line: PackedVector2Array) -> float:
	var best := INF
	for k in line.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[k], line[k + 1])))
	return best


func test_enemies_walk_the_previewed_path_at_an_even_fork() -> void:
	var sim := fork_sim()
	var m := sim.maze
	# The fork is even: the cost to the goal is the same round either side.
	var d_up := m.dist[m.index(5, 1)]
	var d_down := m.dist[m.index(5, 6)]
	eq(d_up, d_down, "both ways round the wall are as long")
	# A tower that does not touch either way: the preview is the walk it would make.
	var tower := m.index(9, 7)
	var preview := m.preview_lines(tower)
	eq(preview.size(), 1, "one line per entrance")
	# Every cell on the path continues exactly like the path from the spawn, so
	# an enemy rerouted mid-way stays on the previewed line.
	var path := m.cells_from(m.spawn_cell("w"))
	for k in path.size():
		eq(m.cells_from(path[k]), path.slice(k), "from cell %d the way goes on along the preview" % path[k])
	sim.build_tower(tower, "archer")
	_silence(sim)
	sim.start_wave()
	var worst := 0.0
	var built_mid := false
	for tick in 30 * 120:
		_silence(sim)
		sim.step(1.0 / 30.0)
		sim.events.clear()
		if tick == 30 * 4 and not built_mid:
			# a tower elsewhere mid-wave makes everyone reroute from where they stand
			built_mid = sim.build_tower(m.index(9, 0), "archer")
			preview = m.preview_lines(-1)
		for e in sim.enemies:
			if m.cell_at(e.centre()) >= 0:
				worst = maxf(worst, _dist_to_line(e.centre(), preview[0]))
		if sim.state != SimWorld.STATE_WAVE:
			break
	check(built_mid, "a tower went up mid-wave")
	check(worst < m.cell * 0.75, "every enemy stayed on the previewed line (worst %.2f m off)" % worst)
	eq(sim.state, SimWorld.STATE_VICTORY, "the wave ended")


func test_each_entrance_gets_its_own_preview_line() -> void:
	var sim := fork_sim(true)
	var m := sim.maze
	var lines := m.preview_lines(m.index(9, 7))
	eq(lines.size(), 2, "two entrances, two lines")
	near(lines[0][0].distance_to(m.spawns["w"].entry), 0.0, "first line starts at the west entrance")
	near(lines[1][0].distance_to(m.spawns["s"].entry), 0.0, "second line starts at the south entrance")
	for id in m.spawns:
		var route := m.spawn_route(id)
		var line: PackedVector2Array = lines[0 if id == "w" else 1]
		for k in 40:
			var p := route.position_at(route.length * k / 40.0)
			if m.cell_at(p) >= 0:
				check(_dist_to_line(p, line) < m.cell * 0.75, "%s route follows its own preview line at %.0f %%" % [id, k * 2.5])


## The quick paths of FlowField (a preview off the walk reuses the walk, a
## build reuses its preview's field, next_cell is memoised, still_open says yes
## early) give exactly what a full Dijkstra on the same grid gives.
func test_quick_preview_and_build_match_a_full_recompute() -> void:
	var mismatches := 0
	var checks := 0
	for id in MEADOWS + ["frostpeak_02"]:
		var ff := FlowField.new(db().levels[id].field)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7 + id.length()
		for step in 150:
			var i := rng.randi() % ff.size()
			if not ff.buildable(i):
				continue
			# the full answer: Dijkstra on the grid with a tower on i
			var grid := ff.blocked.duplicate()
			grid[i] = 2
			var d := ff._costs(grid)
			var want: Array[PackedVector2Array] = []
			var open := true
			for sid in ff.spawns:
				var path := ff.cells_from(ff.spawn_cell(sid), d, grid)
				if path.is_empty():
					open = false
					break
				want.append(ff.polyline(path, ff.spawns[sid].entry))
			var got := ff.preview_lines(i)
			checks += 1
			if open != (not got.is_empty()) or (open and got != want):
				mismatches += 1
			if ff.still_open(i, []) != open:
				mismatches += 1
			if open and rng.randf() < 0.5:
				ff.set_tower(i, true)
				if ff.dist != d:
					mismatches += 1
				var fresh := ff._costs(ff.blocked)
				if ff.dist != fresh:
					mismatches += 1
	check(checks > 300, "enough cells tried (%d)" % checks)
	eq(mismatches, 0, "quick preview / build / still_open match a full recompute")
