extends TestBase
## Greenvale Meadow 3 (a creek with two fords) and 4 (a ruined curtain wall with
## breaches, two entrances): the blocked cells match what the terrain shows, the
## enemies cross where the level says they can, and the new field data is checked.

const CREEK := "greenvale_meadow_03"
const RAMPART := "greenvale_meadow_04"
## Same reach as tools/levels/make_meadow_levels.py (WATER_REACH).
const WATER_REACH := 2.3


func _kind_cells(lv: Dictionary, kind: String) -> Array:
	var out := []
	for b in lv.field.get("blocked", []):
		if b.size() > 2 and b[2] == kind:
			out.append(Vector2i(int(b[0]), int(b[1])))
	return out


func _walk_cells(ff: FlowField) -> Dictionary:
	var on := {}
	for id in ff.spawns:
		var sc: Array = ff.spawns[id].cells
		for c in ff.cells_from(sc[sc.size() / 2]):
			on[c] = true
	return on


func test_creek_cells_match_the_creek_the_terrain_carves() -> void:
	var lv: Dictionary = db().levels[CREEK]
	check(bool(lv.world.get("creek", false)), "meadow 3 has a creek, not a river")
	var ff := FlowField.new(lv.field)
	var terrain := TerrainField.new(lv)
	var water := {}
	for c in _kind_cells(lv, "water"):
		water[c] = true
	var fords := {}
	for f in lv.field.fords:
		fords[Vector2i(int(f[0]), int(f[1]))] = true
	check(water.size() >= 10, "the creek crosses the meadow (%d cells)" % water.size())
	eq(fords.size() >= 2, true, "at least two fords")
	for r in ff.rows:
		for c in ff.cols:
			var i := ff.index(c, r)
			# a small band around the reach: the level's line has sharp corners, the
			# game's line (SimRoute) rounds them
			var d := terrain.river_distance(ff.centre(i))
			var cell := Vector2i(c, r)
			if d < WATER_REACH - 0.3:
				check(water.has(cell) or fords.has(cell), "cell %s is in the creek but neither water nor ford" % cell)
			elif d > WATER_REACH + 0.3:
				check(not water.has(cell) and not fords.has(cell), "cell %s is marked creek but lies on the bank" % cell)
	# Water is below the surface; a ford rises just above it.
	for cell in water:
		var p := ff.centre(ff.index(cell.x, cell.y))
		check(terrain.height(p.x, p.y) < TerrainField.WATER_Y, "water cell %s should be under water" % cell)
	for cell in fords:
		var p := ff.centre(ff.index(cell.x, cell.y))
		check(terrain.height(p.x, p.y) > TerrainField.WATER_Y, "ford %s should be above the water" % cell)


func test_fords_are_walked_but_never_built_on() -> void:
	var lv: Dictionary = db().levels[CREEK]
	var ff := FlowField.new(lv.field)
	var sim := DataLoader.new_sim(db(), CREEK)
	var walk := _walk_cells(ff)
	var crossed := false
	for f in lv.field.fords:
		var i := ff.index(int(f[0]), int(f[1]))
		check(ff.blocked[i] == 0, "ford %s is walkable" % [f])
		check(not ff.buildable(i), "ford %s takes no tower" % [f])
		eq(sim.block_reason(i), "fixed", "ford %s: build refused" % [f])
		crossed = crossed or walk.has(i)
	check(crossed, "the enemies' walk crosses the creek at a ford")
	for cell in _kind_cells(lv, "water"):
		check(not walk.has(ff.index(cell.x, cell.y)), "nobody wades through water cell %s" % cell)


func test_the_walk_goes_through_a_breach_in_the_wall() -> void:
	var lv: Dictionary = db().levels[RAMPART]
	var ff := FlowField.new(lv.field)
	var wall := {}
	for c in _kind_cells(lv, "wall"):
		wall[c] = true
	check(wall.size() >= 10, "a long wall stands on the meadow")
	check(not _kind_cells(lv, "ruin").is_empty(), "fallen stones lie about")
	var walk := _walk_cells(ff)
	var through := false
	for i in walk:
		var cell := Vector2i(ff.col(i), ff.row(i))
		check(not wall.has(cell), "nobody walks through the wall at %s" % cell)
		# column 9 is the wall line: a walked cell there is a breach
		through = through or cell.x == 9
	check(through, "the walk passes a breach")
	eq(ff.spawns.size(), 2, "west and south entrances")


func test_ford_and_obstacle_data_is_checked() -> void:
	var good: Dictionary = db().levels[CREEK]
	eq(DataLoader._validate_field(CREEK, good, db()), PackedStringArray(), "meadow 3 valid")
	eq(DataLoader._validate_field(RAMPART, db().levels[RAMPART], db()), PackedStringArray(), "meadow 4 valid")
	var bad: Dictionary = good.duplicate(true)
	var f0: Array = bad.field.fords[0]
	bad.field.blocked.append([f0[0], f0[1]])
	check(not DataLoader._validate_field(CREEK, bad, db()).is_empty(), "a ford that is also blocked is refused")
	bad = good.duplicate(true)
	bad.field.blocked.append([1, 1, "lava"])
	check(not DataLoader._validate_field(CREEK, bad, db()).is_empty(), "an unknown obstacle kind is refused")
	bad = good.duplicate(true)
	bad.field.fords.append([99, 0])
	check(not DataLoader._validate_field(CREEK, bad, db()).is_empty(), "a ford off the grid is refused")
