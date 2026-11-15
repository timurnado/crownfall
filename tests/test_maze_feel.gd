extends TestBase
## Maze feel: full refund before the first wave, the walk-length label over the
## maze preview and the one-tap "Again" build.


func _field_sim() -> SimWorld:
	var level := {
		"id": "test_field", "mode": "open_field", "start_gold": 2000, "lives": 50, "towers": db().towers.keys(),
		"abilities": [],
		"field": {"rect": [0, 0, 35, 21], "cell": 3.5, "gate": [42, 10.5],
			"spawns": {"w": {"cells": [[0, 2], [0, 3]], "entry": [-8, 10.5]}}, "goals": [[9, 2], [9, 3]]},
		"waves": [{"groups": [{"enemy": "goblin_runner", "count": 1, "interval": 1, "route": "w"}]},
			{"groups": [{"enemy": "goblin_runner", "count": 1, "interval": 1, "route": "w"}]}],
	}
	return SimWorld.new(level, db().towers, db().enemies, db().abilities, db().economy, 1)


func test_full_refund_until_the_first_wave() -> void:
	for sim in [mini_sim([], 2000), _field_sim()]:
		var slot: int = 0 if sim.maze == null else sim.maze.index(4, 1)
		check(sim.full_refund(), "full refund before any wave")
		check(sim.build_tower(slot, "cannon"), "build")
		check(sim.upgrade_tower(slot), "upgrade")
		var paid: int = 2000 - sim.gold
		eq(sim.sell_value(slot), paid, "sell value is everything paid")
		check(sim.sell_tower(slot), "sell")
		eq(sim.gold, 2000, "every coin back")
		# After the first wave starts the normal rate applies again.
		check(sim.build_tower(slot, "archer"), "build again")
		sim.start_wave()
		check(not sim.full_refund(), "no full refund once a wave has started")
		eq(sim.sell_value(slot), int(floor(sim.build_cost("archer") * float(db().economy.sell_refund))), "normal refund")


func test_walk_length_matches_the_routes_and_grows_with_a_wall() -> void:
	var sim := _field_sim()
	var m := sim.maze
	var before := m.walk_length()
	near(before, sim.routes["w"].length, "walk length is the spawn route's length", 0.05)
	# A short wall across the straight walk: the preview predicts the new length.
	var cells := [m.index(5, 1), m.index(5, 2), m.index(5, 3), m.index(5, 4)]
	for i in cells.size() - 1:
		sim.build_tower(cells[i], "archer")
	var now := m.walk_length()
	check(now > before + 1.0, "the wall makes the walk longer: %.1f -> %.1f" % [before, now])
	var predicted := m.walk_length(cells[-1])
	check(predicted > now, "the preview of one more wall cell is longer still")
	sim.build_tower(cells[-1], "archer")
	near(m.walk_length(), predicted, "the preview was exact", 0.05)
	eq(BattleView.walk_text(84.4, 72.0), "84 m  +12", "label text")
	eq(BattleView.walk_text(70.0, 70.2), "70 m  +0", "label text, no change")


func test_closing_the_path_has_no_walk_length() -> void:
	var sim := _field_sim()
	var m := sim.maze
	for r in range(1, 6):
		sim.build_tower(m.index(6, r), "archer")
	eq(m.walk_length(m.index(6, 0)), INF, "closing the last gap: no walk")
	check(m.preview_lines(m.index(6, 0)).is_empty(), "and no preview")


func test_again_offers_the_last_type_this_level_has() -> void:
	# The button itself is driven in tools/demo.tscn (one tap builds there).
	eq(SimWorld.again_choice("", ["archer", "cannon"]), "", "nothing built yet: no Again")
	eq(SimWorld.again_choice("cannon", ["archer", "cannon"]), "cannon", "the last type")
	eq(SimWorld.again_choice("frost", ["archer", "cannon"]), "", "not offered on a level without it")
