class_name FlowField
extends RefCounted
## Route provider for open-field (maze) levels: a grid over the meadow, a flow
## field toward the gate and the SimRoutes enemies follow. Towers stand on cells;
## enemies walk cell to cell (8 neighbours, never cutting a blocked corner) along
## the shortest way to the goal cells, then up the stone road to the gate.
##
## Level data (`field` block, see data/levels/greenvale_meadow_01.json):
##   rect [x0, z0, x1, z1] (metres), cell (metres), gate [x, z],
##   spawns {id: {cells: [[c, r], ...], entry: [x, z]}}, goals [[c, r], ...],
##   blocked [[c, r(, kind)], ...] (nobody builds or walks there; kind is only
##   for the look: rock by default, "shrub", "water", "wall", "ruin"),
##   fords [[c, r], ...] (shallow crossings of a creek: walkable, never built on).
## Cell index = r * cols + c; it doubles as the build slot index in SimWorld.
## Integer costs (10 straight, 14 diagonal) and a fixed neighbour order keep it
## deterministic.

const STRAIGHT := 10
const DIAGONAL := 14
const UNREACHED := 1 << 30
# dc, dr, cost; orthogonal first so ties prefer straight steps
const NEIGHBOURS := [[1, 0, 10], [-1, 0, 10], [0, 1, 10], [0, -1, 10], [1, 1, 14], [-1, 1, 14], [1, -1, 14], [-1, -1, 14]]

var origin: Vector2
var cell: float
var cols: int
var rows: int
var gate: Vector2
var spawns: Dictionary = {}      # id -> {cells: Array[int], entry: Vector2}
var goals: Array[int] = []
var blocked := PackedByteArray()  # 1 rock/shrub, 2 tower
var fixed := PackedByteArray()    # 1 where nothing may ever be built (rocks, spawn and goal cells)
var dist := PackedInt32Array()    # cost to the nearest goal cell, UNREACHED if cut off
var version := 0                  # bumps whenever the field is recomputed
## The last preview's field (a tower on `extra` too): building there next reuses
## it instead of running Dijkstra again (the player always previews a cell first).
var _preview_extra := -1
var _preview_version := -1
var _preview_dist := PackedInt32Array()
## next_cell over the live field, memoised per version (-2 = not worked out yet):
## after a build every walker reroutes along the same few chains of cells.
var _next := PackedInt32Array()
var _next_version := -1


func _init(def: Dictionary) -> void:
	var rect: Array = def.rect
	origin = Vector2(rect[0], rect[1])
	cell = float(def.cell)
	cols = roundi((float(rect[2]) - float(rect[0])) / cell)
	rows = roundi((float(rect[3]) - float(rect[1])) / cell)
	gate = Vector2(def.gate[0], def.gate[1])
	blocked.resize(cols * rows)
	fixed.resize(cols * rows)
	for b in def.get("blocked", []):
		blocked[index(int(b[0]), int(b[1]))] = 1
		fixed[index(int(b[0]), int(b[1]))] = 1
	for f in def.get("fords", []):
		fixed[index(int(f[0]), int(f[1]))] = 1
	for g in def.goals:
		goals.append(index(int(g[0]), int(g[1])))
		fixed[goals[-1]] = 1
	for id in def.spawns:
		var s: Dictionary = def.spawns[id]
		var cells: Array[int] = []
		for c in s.cells:
			cells.append(index(int(c[0]), int(c[1])))
			fixed[cells[-1]] = 1
		spawns[id] = {"cells": cells, "entry": Vector2(s.entry[0], s.entry[1])}
	recompute()


func size() -> int:
	return cols * rows


func index(c: int, r: int) -> int:
	return r * cols + c


func col(i: int) -> int:
	return i % cols


func row(i: int) -> int:
	return i / cols


func centre(i: int) -> Vector2:
	return origin + Vector2((col(i) + 0.5) * cell, (row(i) + 0.5) * cell)


func contains(p: Vector2) -> bool:
	return p.x >= origin.x and p.y >= origin.y and p.x < origin.x + cols * cell and p.y < origin.y + rows * cell


## Cell under a point, or -1 off the grid.
func cell_at(p: Vector2) -> int:
	if not contains(p):
		return -1
	return index(clampi(floori((p.x - origin.x) / cell), 0, cols - 1), clampi(floori((p.y - origin.y) / cell), 0, rows - 1))


func is_free(i: int) -> bool:
	return blocked[i] == 0


## Can a tower ever stand here (ignoring paths and enemies)?
func buildable(i: int) -> bool:
	return i >= 0 and i < size() and fixed[i] == 0 and blocked[i] == 0


func set_tower(i: int, on: bool) -> void:
	blocked[i] = 2 if on else 0
	if on and i == _preview_extra and version == _preview_version:
		dist = _preview_dist  # the preview of this very cell already has it
		version += 1
	else:
		recompute()


# ------------------------------------------------------------------ flow field

## Dijkstra from every goal cell over free cells (binary heap of cost << 16 | cell).
func recompute() -> void:
	dist = _costs(blocked)
	version += 1


## (The same rules as _step_ok, written out inline: this runs on every tap and
## build on the open field, and GDScript calls and untyped arrays cost.)
func _costs(grid: PackedByteArray) -> PackedInt32Array:
	var d := PackedInt32Array()
	var n := cols * rows
	d.resize(n)
	d.fill(UNREACHED)
	var heap := PackedInt64Array()
	for g in goals:
		if grid[g] == 0:
			d[g] = 0
			_push(heap, g)
	while not heap.is_empty():
		var top := _pop(heap)
		var i := int(top & 0xFFFF)
		var di := int(top >> 16)
		if di > d[i]:
			continue
		var c := i % cols
		var r := i / cols
		var e := c + 1 < cols and grid[i + 1] == 0
		var w := c > 0 and grid[i - 1] == 0
		var s := r + 1 < rows and grid[i + cols] == 0
		var nn := r > 0 and grid[i - cols] == 0
		# orthogonal steps, then diagonals only past two free cells (NEIGHBOURS order)
		var nd := di + STRAIGHT
		if e and nd < d[i + 1]:
			d[i + 1] = nd
			_push(heap, i + 1, nd)
		if w and nd < d[i - 1]:
			d[i - 1] = nd
			_push(heap, i - 1, nd)
		if s and nd < d[i + cols]:
			d[i + cols] = nd
			_push(heap, i + cols, nd)
		if nn and nd < d[i - cols]:
			d[i - cols] = nd
			_push(heap, i - cols, nd)
		nd = di + DIAGONAL
		var j := i + cols + 1
		if e and s and grid[j] == 0 and nd < d[j]:
			d[j] = nd
			_push(heap, j, nd)
		j = i + cols - 1
		if w and s and grid[j] == 0 and nd < d[j]:
			d[j] = nd
			_push(heap, j, nd)
		j = i - cols + 1
		if e and nn and grid[j] == 0 and nd < d[j]:
			d[j] = nd
			_push(heap, j, nd)
		j = i - cols - 1
		if w and nn and grid[j] == 0 and nd < d[j]:
			d[j] = nd
			_push(heap, j, nd)
	return d


## A move from (c, r) to (nc, nr): on the grid, free, and a diagonal only when
## both cells beside it are free (no squeezing between two towers).
func _step_ok(grid: PackedByteArray, c: int, r: int, nc: int, nr: int) -> bool:
	if nc < 0 or nr < 0 or nc >= cols or nr >= rows or grid[index(nc, nr)] != 0:
		return false
	if nc != c and nr != r:
		return grid[index(nc, r)] == 0 and grid[index(c, nr)] == 0
	return true


static func _push(heap: PackedInt64Array, i: int, cost := 0) -> void:
	heap.append((int(cost) << 16) | i)
	var k := heap.size() - 1
	while k > 0:
		var p := (k - 1) >> 1
		if heap[p] <= heap[k]:
			break
		var t := heap[p]
		heap[p] = heap[k]
		heap[k] = t
		k = p


static func _pop(heap: PackedInt64Array) -> int:
	var top := heap[0]
	var last := heap[heap.size() - 1]
	heap.resize(heap.size() - 1)
	if heap.is_empty():
		return top
	heap[0] = last
	var k := 0
	var n := heap.size()
	while true:
		var l := k * 2 + 1
		var r := l + 1
		var m := k
		if l < n and heap[l] < heap[m]:
			m = l
		if r < n and heap[r] < heap[m]:
			m = r
		if m == k:
			break
		var t := heap[m]
		heap[m] = heap[k]
		heap[k] = t
		k = m
	return top


# ------------------------------------------------------------------ blocking rule

## Would every spawn cell and every cell in `must_reach` still reach a goal if
## `extra` were blocked too? 4-neighbour BFS: diagonals that never squeeze
## between blocked cells reach exactly the same cells.
func still_open(extra: int, must_reach: Array) -> bool:
	if extra >= 0 and dist[extra] < UNREACHED:
		# quick yes: every spawn and every cell to reach keeps its own walk
		var paths := []
		for id in spawns:
			for s in spawns[id].cells:
				paths.append(cells_from(s))
		for i in must_reach:
			if i >= 0:
				paths.append(cells_from(i))
		if keeps_paths(extra, paths):
			return true
	var grid := blocked.duplicate()
	if extra >= 0:
		grid[extra] = 2
	var seen := PackedByteArray()
	seen.resize(size())
	var queue := PackedInt32Array()
	for g in goals:
		if grid[g] == 0:
			seen[g] = 1
			queue.append(g)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		var c := col(i)
		var r := row(i)
		for nb in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var nc: int = c + nb[0]
			var nr: int = r + nb[1]
			if nc < 0 or nr < 0 or nc >= cols or nr >= rows:
				continue
			var j := index(nc, nr)
			if seen[j] == 0 and grid[j] == 0:
				seen[j] = 1
				queue.append(j)
	for id in spawns:
		for s in spawns[id].cells:
			if seen[s] == 0:
				return false
	for i in must_reach:
		if i >= 0 and seen[i] == 0:
			return false
	return true


# ------------------------------------------------------------------ paths

## Cells from `start` to a goal cell following the flow field (`d`: costs to use,
## default the live field). Empty if `start` is cut off.
## The step out of a cell depends on that cell only (next_cell), never on how a
## walker got there, so the maze preview, a new enemy and an enemy rerouted from
## the middle of the path all take the same way at every fork.
func cells_from(start: int, d: PackedInt32Array = PackedInt32Array(), grid: PackedByteArray = PackedByteArray()) -> Array[int]:
	if d.is_empty():
		d = dist
	if grid.is_empty():
		grid = blocked
	var out: Array[int] = []
	if start < 0 or d[start] >= UNREACHED:
		return out
	var live := d == dist and grid == blocked
	if live and _next_version != version:
		_next.resize(size())
		_next.fill(-2)
		_next_version = version
	var i := start
	out.append(i)
	while d[i] > 0 and out.size() <= size():
		if live:
			if _next[i] == -2:
				_next[i] = next_cell(i, d, grid)
			i = _next[i]
		else:
			i = next_cell(i, d, grid)
		if i < 0:
			break
		out.append(i)
	return out


## The next cell on the shortest way from `i`: the neighbour with the least
## step + remaining cost; among equal ways the one that leaves the least to go
## (a diagonal, so walkers cut across first and finish straight), then the
## fixed neighbour order (east, west, south, north, then the diagonals), so the
## choice at a fork is stable.
func next_cell(i: int, d: PackedInt32Array = PackedInt32Array(), grid: PackedByteArray = PackedByteArray()) -> int:
	if d.is_empty():
		d = dist
	if grid.is_empty():
		grid = blocked
	var c := col(i)
	var r := row(i)
	var best := -1
	var best_cost := UNREACHED
	var best_left := UNREACHED
	for nb in NEIGHBOURS:
		var nc: int = c + nb[0]
		var nr: int = r + nb[1]
		if not _step_ok(grid, c, r, nc, nr):
			continue
		var j := index(nc, nr)
		if d[j] >= UNREACHED:
			continue
		var cost: int = d[j] + nb[2]
		if cost < best_cost or (cost == best_cost and d[j] < best_left):
			best = j
			best_cost = cost
			best_left = d[j]
	return best


## The cell every enemy of spawn `id` starts its walk from (and the preview draws from).
func spawn_cell(id: String) -> int:
	var cells: Array = spawns[id].cells
	return cells[cells.size() / 2]


## The walking line for a path of cells: cell centres (straight runs merged),
## then the gate. `from` is prepended as the first point.
func polyline(cells: Array[int], from: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array([from])
	for k in cells.size():
		var p := centre(cells[k])
		# drop the middle of straight runs
		if k > 0 and k + 1 < cells.size():
			var a := cells[k] - cells[k - 1]
			var b := cells[k + 1] - cells[k]
			if a == b:
				continue
		if p.distance_squared_to(pts[pts.size() - 1]) > 0.01:
			pts.append(p)
	pts.append(gate)
	return pts


## Route for a new enemy of spawn `id`: from the forest entry to the spawn's
## middle cell, then the flow path, the very line the maze preview draws.
## (`k`, the enemy's turn at this spawn, is kept for callers; the sideways
## spread of a group is the enemies' own jitter.)
func spawn_route(id: String, _k := -1) -> SimRoute:
	var pts := polyline(cells_from(spawn_cell(id)), spawns[id].entry)
	return SimRoute.from_points(id, pts)


## A walking enemy's route after the field changed: from where it stands,
## through its current cell's centre only when the straight line to the next
## cell would brush a blocked cell, then on along the flow. `base` is the
## distance it has already walked, so progress keeps counting up.
func reroute(id: String, at: Vector2, base: float) -> SimRoute:
	var here := cell_at(at)
	if here < 0 or dist[here] >= UNREACHED:
		# still in the forest entry (or off the grid): head for the nearest spawn cell
		var best := -1
		for s in spawns[id].cells:
			if best < 0 or centre(s).distance_squared_to(at) < centre(best).distance_squared_to(at):
				best = s
		here = best
		var pts := polyline(cells_from(here), at)
		return SimRoute.from_points(id, pts, base)
	var cells := cells_from(here)
	if cells.size() > 1 and _line_clear(at, centre(cells[1])):
		cells.remove_at(0)
	return SimRoute.from_points(id, polyline(cells, at), base)


## True if a walker going straight from a to b stays on free cells (sampled
## every half metre, 0.6 m to either side).
func _line_clear(a: Vector2, b: Vector2) -> bool:
	var v := b - a
	var n := maxi(1, ceili(v.length() / 0.5))
	var side := Vector2(-v.y, v.x).normalized() * 0.6 if v.length() > 0.001 else Vector2.ZERO
	for k in n + 1:
		var p := a + v * (float(k) / n)
		for q in [p, p + side, p - side]:
			var i := cell_at(q)
			if i >= 0 and blocked[i] != 0:
				return false
	return true


## Length in metres of the shortest walk from each spawn, summed (for the bot
## and the maze preview). `extra` is a hypothetical extra tower cell.
func total_path(extra := -1) -> float:
	var d := dist
	if extra >= 0:
		var grid := blocked.duplicate()
		grid[extra] = 2
		d = _costs(grid)
	var total := 0.0
	for id in spawns:
		var cells: Array = spawns[id].cells
		var s: int = cells[cells.size() / 2]
		if d[s] >= UNREACHED:
			return INF
		total += d[s] * cell / STRAIGHT
	return total


## Walking lines from each spawn if a tower stood on `extra` too (the maze
## preview); the live field is untouched. Empty if that would cut a spawn off.
## With `extra` -1, the current walking lines.
func preview_lines(extra: int) -> Array[PackedVector2Array]:
	var paths := []
	for id in spawns:
		paths.append(cells_from(spawn_cell(id)))
	if extra >= 0 and not keeps_paths(extra, paths):
		var grid := blocked.duplicate()
		grid[extra] = 2
		var d := _costs(grid)
		_preview_extra = extra
		_preview_version = version
		_preview_dist = d
		paths.clear()
		for id in spawns:
			paths.append(cells_from(spawn_cell(id), d, grid))
	var out: Array[PackedVector2Array] = []
	var k := 0
	for id in spawns:
		var path: Array[int] = paths[k]
		k += 1
		if path.is_empty():
			return []
		out.append(polyline(path, spawns[id].entry))
	return out


## True if a tower on `extra` leaves every walk in `paths` (cells from
## cells_from on the live field) exactly as it is: `extra` is on none of them
## and is not a corner beside one of their diagonal steps. Blocking a cell only
## raises costs, so each path keeps its cost, nothing else gets cheaper, and
## next_cell picks the same neighbour at every step: no Dijkstra needed.
func keeps_paths(extra: int, paths: Array) -> bool:
	for path: Array[int] in paths:
		if path.is_empty():
			return false
		for k in path.size():
			var a: int = path[k]
			if a == extra:
				return false
			if k + 1 < path.size():
				var b: int = path[k + 1]
				var ca := a % cols
				var cb := b % cols
				if ca != cb and a / cols != b / cols:
					# diagonal step: the two cells beside it must stay free
					if extra == (a / cols) * cols + cb or extra == (b / cols) * cols + ca:
						return false
	return true


## Metres the enemies walk from the spawns to the gate (every spawn's walk
## summed, corners rounded as they take them); `extra` as in preview_lines.
## INF if that tower would cut a spawn off. Shown on the maze preview.
func walk_length(extra := -1) -> float:
	var lines := preview_lines(extra)
	if lines.is_empty():
		return INF
	var total := 0.0
	for pts in lines:
		total += SimRoute.from_points("", pts).length
	return total
