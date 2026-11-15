class_name SimWorld
extends RefCounted
## Deterministic, engine-independent battle simulation.
##
## Owns every gameplay rule (movement, targeting, damage, economy, waves,
## abilities). It never touches nodes: the presentation layer sends commands
## (build_tower, start_wave, ...) and reads `events` + public state each frame.
## That keeps the rules testable headless and lets balance bots play levels.

const STATE_BUILD := "build"
const STATE_WAVE := "wave"
const STATE_VICTORY := "victory"
const STATE_DEFEAT := "defeat"

class Projectile:
	extends RefCounted
	var uid: int
	var kind: String
	var pos: Vector2
	var target_uid: int
	var target_pos: Vector2
	var speed: float
	var stats: Dictionary
	var damage_type: String
	var hits_air: bool

var level: Dictionary
var tower_defs: Dictionary
var enemy_defs: Dictionary
var ability_defs: Dictionary
var economy: Dictionary

var state := STATE_BUILD
var gold := 0
var lives := 0
var max_lives := 0
var wave_index := -1  # index of the wave in progress / last started
var time := 0.0
var routes: Dictionary = {}
var slots: PackedVector2Array
## Open-field levels (level.mode "open_field"): the grid and flow field enemies
## follow; every cell is a build slot (slot index = cell index). Null on road levels.
var maze: FlowField
var air_routes: Dictionary = {}  # open field: spawn id -> straight flight to the gate
var _spawn_turn: Dictionary = {}  # open field: spawn id -> next entry cell (round robin)
var towers: Dictionary = {}  # slot index -> SimTower
var enemies: Array[SimEnemy] = []
var projectiles: Array[Projectile] = []
var ability_cooldowns: Dictionary = {}
var barrier_points := 0
var barrier_time := 0.0
var events: Array[Dictionary] = []
var stats := {"kills": 0, "leaks": 0, "gold_earned": 0, "towers_built": 0}
var cooldown_scale := 1.0   # Crown Shard perk: shorter ability cooldowns
var refund_bonus := 0.0     # Crown Shard perk: better sell refund

var _rng := RandomNumberGenerator.new()
var _next_uid := 1
var _pending_spawns: Array[Dictionary] = []
var _wave_time := 0.0
var _pending_strikes: Array[Dictionary] = []
var _by_uid: Dictionary = {}
var _pending_splits: Array[SimEnemy] = []


func _init(level_def: Dictionary, towers_def: Dictionary, enemies_def: Dictionary,
		abilities_def: Dictionary, economy_def: Dictionary, rng_seed := 1) -> void:
	level = level_def
	tower_defs = towers_def
	enemy_defs = enemies_def
	ability_defs = abilities_def
	economy = economy_def
	_rng.seed = rng_seed
	gold = int(level.start_gold)
	lives = int(level.lives)
	max_lives = lives
	for id in level.get("routes", {}):
		var r: Dictionary = level.routes[id]
		routes[id] = SimRoute.new(id, r.points, r.get("air", false), true)
	if is_open_field():
		maze = FlowField.new(level.field)
		for i in maze.size():
			slots.append(maze.centre(i))
		for id in maze.spawns:
			routes[id] = maze.spawn_route(id)
			air_routes[id] = SimRoute.from_points(id, PackedVector2Array([maze.spawns[id].entry, maze.gate]), 0.0, true)
			_spawn_turn[id] = 0
	for s in level.get("build_slots", []):
		slots.append(Vector2(s[0], s[1]))
	for id in level.get("abilities", []):
		ability_cooldowns[id] = 0.0


## Crown Shard upgrades (data/perks.json) bought in the meta game: id -> rank.
## Call once, before the first wave.
func apply_perks(perk_defs: Dictionary, ranks: Dictionary) -> void:
	for id in ranks:
		var r := int(ranks[id])
		if not perk_defs.has(id) or r <= 0:
			continue
		var steps: Array = perk_defs[id].ranks
		var v := float(steps[mini(r, steps.size()) - 1].value)
		match perk_defs[id].stat:
			"start_gold": gold += int(v)
			"ability_cooldown": cooldown_scale = 1.0 - v
			"sell_refund": refund_bonus = v


# ---------------------------------------------------------------- commands

func is_open_field() -> bool:
	return level.get("mode", "") == "open_field"


## Does a wave group fly? (On open fields a group names a spawn, not a route.)
func group_is_air(g: Dictionary) -> bool:
	return bool(enemy_defs[g.enemy].get("flying", false))

func wave_count() -> int:
	return level.waves.size()


func can_start_wave() -> bool:
	return state == STATE_BUILD and wave_index + 1 < wave_count()


func start_wave() -> bool:
	if not can_start_wave():
		return false
	wave_index += 1
	state = STATE_WAVE
	_wave_time = 0.0
	_pending_spawns.clear()
	for g in level.waves[wave_index].groups:
		var t: float = g.get("delay", 0.0)
		for i in int(g.count):
			_pending_spawns.append({"t": t + i * float(g.interval), "enemy": g.enemy, "route": g.route, "start": float(g.get("start", 0.0))})
	_pending_spawns.sort_custom(func(a, b): return a.t < b.t)
	events.append({"t": "wave_start", "index": wave_index, "boss": level.waves[wave_index].get("boss", false)})
	return true


func build_cost(type_id: String) -> int:
	return int(tower_defs[type_id].levels[0].cost)


func can_build(slot: int, type_id: String) -> bool:
	return _playing() and slot >= 0 and slot < slots.size() and not towers.has(slot) \
		and tower_defs.has(type_id) and type_id in level.towers and gold >= build_cost(type_id) \
		and block_reason(slot) == ""


## The tower type the build menu offers as "Again": the last one built, if
## this level has it.
static func again_choice(last: String, level_towers: Array) -> String:
	return last if last != "" and last in level_towers else ""


## Why a tower cannot stand on this slot whatever it costs: "" (it can),
## "fixed" (rock, spawn or gate cell), "occupied" (an enemy stands there) or
## "path" (it would leave a spawn or a walking enemy no way to the gate).
## Always "" on road levels.
func block_reason(slot: int) -> String:
	if maze == null:
		return ""
	if not maze.buildable(slot):
		return "fixed"
	var reach: Array = []
	for e in enemies:
		if not e.alive or e.flying or e.def.has("flight"):
			continue
		for c in _cells_under(e):
			if c == slot:
				return "occupied"
			reach.append(c)
	return "" if maze.still_open(slot, reach) else "path"


## Cells an enemy stands on (its centre line, its body, its radius around it).
func _cells_under(e: SimEnemy) -> Array:
	var out := []
	var r := float(e.def.radius)
	for p in [e.pos, e.centre(), e.pos + Vector2(r, 0), e.pos - Vector2(r, 0), e.pos + Vector2(0, r), e.pos - Vector2(0, r)]:
		var c := maze.cell_at(p)
		if c >= 0 and c not in out:
			out.append(c)
	return out


## Open field: the field changed, so every route follows the new flow. Walkers
## carry on from where they stand (their walked distance is kept).
func _reroute() -> void:
	for id in maze.spawns:
		routes[id] = maze.spawn_route(id)
	for e in enemies:
		if e.alive and not e.flying and not e.def.has("flight"):
			e.route = maze.reroute(e.route.id, e.centre(), e.dist)
	events.append({"t": "maze_changed", "version": maze.version})


func build_tower(slot: int, type_id: String) -> bool:
	if not can_build(slot, type_id):
		return false
	var t := SimTower.new()
	t.slot = slot
	t.type_id = type_id
	t.def = tower_defs[type_id]
	t.pos = slots[slot]
	t.invested = build_cost(type_id)
	gold -= t.invested
	towers[slot] = t
	stats.towers_built += 1
	events.append({"t": "tower_built", "slot": slot})
	if maze:
		maze.set_tower(slot, true)
		_reroute()
	return true


## `branch_id` is required when the next tier is a branch choice (see SimTower.needs_branch).
func can_upgrade(slot: int, branch_id := "") -> bool:
	if not _playing() or not towers.has(slot):
		return false
	var t: SimTower = towers[slot]
	if not t.can_upgrade():
		return false
	if t.needs_branch() and branch_id not in t.branch_ids():
		return false
	return gold >= t.upgrade_cost(branch_id)


func upgrade_tower(slot: int, branch_id := "") -> bool:
	if not can_upgrade(slot, branch_id):
		return false
	var t: SimTower = towers[slot]
	var cost := t.upgrade_cost(branch_id)
	gold -= cost
	t.invested += cost
	if t.needs_branch():
		t.branch = branch_id
	t.level += 1
	events.append({"t": "tower_upgraded", "slot": slot, "branch": t.branch})
	return true


## Before the first wave every tower sells for what was paid (players try out
## their maze or plan freely); after that the economy's refund rate applies.
func sell_value(slot: int) -> int:
	if not towers.has(slot):
		return 0
	if full_refund():
		return int(towers[slot].invested)
	return int(floor(towers[slot].invested * (float(economy.sell_refund) + refund_bonus)))


func full_refund() -> bool:
	return wave_index < 0


func sell_tower(slot: int) -> bool:
	if not _playing() or not towers.has(slot):
		return false
	gold += sell_value(slot)
	towers.erase(slot)
	events.append({"t": "tower_sold", "slot": slot})
	if maze:
		maze.set_tower(slot, false)
		_reroute()
	return true


func set_target_mode(slot: int, mode: String) -> bool:
	if not towers.has(slot) or mode not in SimTower.TARGET_MODES:
		return false
	towers[slot].target_mode = mode
	return true


func can_cast(id: String) -> bool:
	return _playing() and ability_cooldowns.has(id) and ability_cooldowns[id] <= 0.0


func cast_ability(id: String, at: Vector2) -> bool:
	if not can_cast(id):
		return false
	var a: Dictionary = ability_defs[id]
	ability_cooldowns[id] = float(a.cooldown) * cooldown_scale
	match id:
		"meteor":
			_pending_strikes.append({"t": float(a.delay), "pos": at, "def": a})
		"frost_nova":
			for e in enemies:
				if e.alive and e.pos.distance_to(at) <= float(a.radius):
					e.freeze_time = maxf(e.freeze_time, float(a.boss_freeze if e.def.get("boss", false) else a.freeze))
					if e.def.has("quench"):
						e.quench_floor_time = maxf(e.quench_floor_time, float(e.def.quench.nova_duration))
		"barrier":
			barrier_points = int(a.absorb)
			barrier_time = float(a.duration)
	events.append({"t": "ability", "id": id, "pos": at})
	return true


func enemy_by_uid(uid: int) -> SimEnemy:
	return _by_uid.get(uid)


func stars() -> int:
	if state != STATE_VICTORY:
		return 0
	var ratio := float(lives) / float(max_lives)
	var n := 0
	for th in economy.star_thresholds:
		if ratio >= float(th):
			n += 1
	return n


# ------------------------------------------------------------------- tick

func step(dt: float) -> void:
	if not _playing():
		return
	time += dt
	for id in ability_cooldowns:
		ability_cooldowns[id] = maxf(0.0, ability_cooldowns[id] - dt)
	if barrier_time > 0.0:
		barrier_time -= dt
		if barrier_time <= 0.0:
			barrier_points = 0
	if state == STATE_WAVE:
		_spawn(dt)
	_update_strikes(dt)
	_update_enemies(dt)
	_update_towers(dt)
	_update_projectiles(dt)
	_do_splits()
	_cleanup()
	_check_end()


func _playing() -> bool:
	return state == STATE_BUILD or state == STATE_WAVE


func _spawn(dt: float) -> void:
	_wave_time += dt
	while not _pending_spawns.is_empty() and _pending_spawns[0].t <= _wave_time:
		var s: Dictionary = _pending_spawns.pop_front()
		spawn_enemy(s.enemy, s.route, s.start)


func spawn_enemy(type_id: String, route_id: String, at_dist := 0.0) -> SimEnemy:
	var e := SimEnemy.new()
	e.uid = _next_uid
	_next_uid += 1
	e.type_id = type_id
	e.def = enemy_defs[type_id]
	e.flying = e.def.get("flying", false)
	if maze and maze.spawns.has(route_id):
		if e.flying:
			e.route = air_routes[route_id]
		else:
			e.route = maze.spawn_route(route_id, _spawn_turn[route_id])
			_spawn_turn[route_id] += 1
	else:
		e.route = routes[route_id]
	e.dist = at_dist
	e.max_health = float(e.def.health)
	e.health = e.max_health
	e.max_shield = float(e.def.get("shield", 0.0))
	e.shield = e.max_shield
	e.lateral = _rng.randf_range(-0.9, 0.9)
	e.skill_timer = _rng.randf_range(0.5, 1.5)
	e.emerge_time = float(e.def.get("emerge", 0.0))
	if e.def.has("breath"):
		e.skill_timer = float(e.def.breath.get("first", e.def.breath.interval))
	if maze and not e.flying:
		e.jitter = Vector2(e.lateral, _rng.randf_range(-0.9, 0.9)) * 0.7
	_place(e)
	enemies.append(e)
	_by_uid[e.uid] = e
	events.append({"t": "spawn", "uid": e.uid})
	return e


func _place(e: SimEnemy) -> void:
	if e.def.has("flight"):
		e.pos = e.route.position_at(e.dist) + flight_offset(e)
		return
	if e.jitter != Vector2.ZERO:
		e.pos = e.route.position_at(e.dist) + e.jitter
		return
	var dir := e.route.direction_at(e.dist)
	e.pos = e.route.position_at(e.dist) + Vector2(-dir.y, dir.x) * e.lateral


## Flyers with `flight` swing from side to side over their straight air route:
## a sine wave across it, tapering to nothing at both ends (it leaves its spawn
## and reaches the gate on the route itself).
func flight_offset(e: SimEnemy) -> Vector2:
	var f: Dictionary = e.def.flight
	var along := clampf(e.dist / maxf(e.route.length, 0.01), 0.0, 1.0)
	var side := float(f.amplitude) * sin(e.dist * TAU / float(f.wavelength)) * sin(PI * along)
	var dir := e.route.direction_at(e.dist)
	return Vector2(-dir.y, dir.x) * side


## Where a flyer comes down: the nearest point on a road (roads are kept clear
## of houses, trees and towers), on open fields the nearest cell without a
## tower or rock. Where it is, if the level has neither.
func landing_spot(p: Vector2) -> Vector2:
	var best := p
	var best_d := INF
	if maze:
		for i in maze.size():
			if maze.is_free(i) and maze.centre(i).distance_to(p) < best_d:
				best_d = maze.centre(i).distance_to(p)
				best = maze.centre(i)
		return best
	for id in routes:
		var r: SimRoute = routes[id]
		if r.is_air:
			continue
		var c := r.closest_point(p)
		if c.distance_to(p) < best_d:
			best_d = c.distance_to(p)
			best = c
	return best


## `landing`: below a share of its health a flyer comes down once (at
## landing_spot) and stays on the ground for a while: ground towers can hit it
## and it takes extra damage. Taking off, it climbs back onto its flight line.
func _update_landing(e: SimEnemy, dt: float) -> bool:
	if e.land_time > 0.0:
		e.land_time -= dt
		if e.land_time <= 0.0:
			e.land_time = 0.0
			e.flying = true
			events.append({"t": "take_off", "uid": e.uid})
			return false
		return true
	if not e.landed and e.health <= float(e.def.landing.at) * e.max_health:
		e.landed = true
		e.flying = false
		e.land_time = float(e.def.landing.duration)
		e.pos = landing_spot(e.pos)
		events.append({"t": "land", "uid": e.uid, "pos": e.pos})
		return true
	return false


func _update_enemies(dt: float) -> void:
	for e in enemies:
		if not e.alive:
			continue
		# status effects
		if e.burn_time > 0.0:
			e.burn_time -= dt
			e.health -= e.burn_dps * dt
			if e.health <= 0.0:
				_kill(e)
				continue
		if e.poison_time > 0.0:
			e.poison_time -= dt
			e.health -= e.poison_dps * dt
			if e.health <= 0.0:
				_kill(e)
				continue
		elif e.def.has("regen") and e.health < e.max_health:
			e.health = minf(e.max_health, e.health + float(e.def.regen) * dt)
		if e.burn_time > 0.0 or e.poison_time > 0.0:
			_check_split(e)
		if e.slow_time > 0.0:
			e.slow_time -= dt
			if e.slow_time <= 0.0:
				e.slow_factor = 0.0
		if e.haste_time > 0.0:
			e.haste_time -= dt
			if e.haste_time <= 0.0:
				e.haste = 0.0
		if e.quench_time > 0.0:
			e.quench_time -= dt
			if e.quench_time <= 0.0:
				e.quench_stacks = 0
		e.quench_floor_time = maxf(0.0, e.quench_floor_time - dt)
		if e.aura_time > 0.0:
			e.aura_time -= dt
			_heat_aura(e)
		if e.def.has("landing") and _update_landing(e, dt):
			continue
		if e.emerge_time > 0.0:
			e.emerge_time -= dt
			continue
		if e.freeze_time > 0.0:
			e.freeze_time -= dt
			continue
		# special behaviours
		e.skill_timer -= dt
		if e.skill_timer <= 0.0:
			_use_skill(e)
		# movement
		e.dist += float(e.def.speed) * (1.0 - e.slow_factor) * (1.0 + e.haste) * dt
		if e.dist >= e.route.length:
			_leak(e)
		else:
			_place(e)


func _use_skill(e: SimEnemy) -> void:
	var d := e.def
	if d.has("breath"):
		_breath(e)
	elif d.has("heal"):
		var h: Dictionary = d.heal
		e.skill_timer = float(h.interval)
		var healed := false
		for o in enemies:
			if o.alive and o != e and o.health < o.max_health and o.pos.distance_to(e.pos) <= float(h.radius):
				o.health = minf(o.max_health, o.health + float(h.amount))
				healed = true
		if healed:
			events.append({"t": "heal", "uid": e.uid, "radius": h.radius})
	elif d.has("suppress"):
		var s: Dictionary = d.suppress
		e.skill_timer = float(s.interval)
		var best: SimTower = null
		var best_d := float(s.range)
		for slot in towers:
			var t: SimTower = towers[slot]
			var dd := t.pos.distance_to(e.pos)
			if dd <= best_d:
				best_d = dd
				best = t
		if best:
			best.suppress_factor = float(s.factor)
			best.suppress_time = float(s.duration)
			events.append({"t": "suppress", "uid": e.uid, "slot": best.slot})
	elif d.has("rally"):
		var r: Dictionary = d.rally
		e.skill_timer = float(r.interval)
		for o in enemies:
			if o.alive and o != e and o.pos.distance_to(e.pos) <= float(r.radius):
				o.haste = float(r.speed_bonus)
				o.haste_time = float(r.duration)
		events.append({"t": "rally", "uid": e.uid, "radius": r.radius})
	else:
		e.skill_timer = INF


## `breath`: ices over the nearest tower in range (not one already iced), which
## stops shooting for a while. Nothing in range: looks again in a second.
func _breath(e: SimEnemy) -> void:
	var b: Dictionary = e.def.breath
	var best: SimTower = null
	var best_d := float(b.range)
	for slot in towers:
		var t: SimTower = towers[slot]
		var dd := t.pos.distance_to(e.pos)
		if dd <= best_d and t.freeze_time <= 0.0:
			best_d = dd
			best = t
	if best == null:
		e.skill_timer = 1.0
		return
	e.skill_timer = float(b.interval)
	best.freeze_time = float(b.duration)
	events.append({"t": "breath", "uid": e.uid, "slot": best.slot, "pos": e.pos, "duration": float(b.duration)})


## Towers near a boss that just split fire slower (the same rule as suppression).
func _heat_aura(e: SimEnemy) -> void:
	var a: Dictionary = e.def.split.aura
	for slot in towers:
		var t: SimTower = towers[slot]
		if t.pos.distance_to(e.pos) <= float(a.radius):
			t.suppress_factor = maxf(t.suppress_factor if t.suppress_time > 0.0 else 0.0, float(a.factor))
			t.suppress_time = maxf(t.suppress_time, 0.2)


## Bosses with `split` shed minions as their health crosses each threshold.
## Queued from damage_enemy and done here, so no list is changed mid-loop.
func _do_splits() -> void:
	for e in _pending_splits:
		var sp: Dictionary = e.def.split
		var at: Array = sp.at
		while e.alive and e.splits_done < at.size() and e.health <= float(at[e.splits_done]) * e.max_health:
			e.splits_done += 1
			for i in int(sp.count):
				var m := spawn_enemy(sp.spawn, e.route.id, maxf(0.0, e.dist - 1.0 - i * 1.5))
				m.route = e.route  # just behind it on its own way (open field: its own route)
				m.lateral = clampf(e.lateral + (i - 0.5) * 1.2, -0.9, 0.9)
				_place(m)
			if sp.has("aura"):
				e.aura_time = float(sp.aura.duration)
			events.append({"t": "split", "uid": e.uid, "pos": e.pos, "radius": float(sp.aura.radius) if sp.has("aura") else 0.0})
	_pending_splits.clear()


func _update_towers(dt: float) -> void:
	for slot in towers:
		var t: SimTower = towers[slot]
		if t.suppress_time > 0.0:
			t.suppress_time -= dt
			if t.suppress_time <= 0.0:
				t.suppress_factor = 0.0
		if t.freeze_time > 0.0:
			t.freeze_time = maxf(0.0, t.freeze_time - dt)
			if t.freeze_time > 0.0:
				continue
			events.append({"t": "thaw", "slot": t.slot})
		t.cooldown -= dt * (1.0 - t.suppress_factor)
		if t.cooldown > 0.0:
			continue
		var s := t.stats()
		var targets := _pick_targets(t, int(s.get("multishot", 1)))
		if targets.is_empty():
			t.cooldown = 0.0
			continue
		t.cooldown = float(s.cooldown)
		t.target_uid = targets[0].uid
		for target in targets:
			_fire(t, target, s)


func _pick_target(t: SimTower) -> SimEnemy:
	var best := _pick_targets(t, 1)
	return null if best.is_empty() else best[0]


## The `count` best targets in range by the tower's targeting mode (best first).
func _pick_targets(t: SimTower, count: int) -> Array[SimEnemy]:
	var s := t.stats()
	var rng2: float = float(s.range) * float(s.range)
	var hits_air: bool = t.def.targets_air
	var wants_fresh := s.has("poison_dps") or s.has("slow")
	var picked: Array[SimEnemy] = []
	var scores: Array[float] = []
	for e in enemies:
		if not e.alive or (e.flying and not hits_air):
			continue
		var d2 := e.pos.distance_squared_to(t.pos)
		if d2 > rng2:
			continue
		var score: float
		match t.target_mode:
			"last": score = -e.progress()
			"strong": score = e.health + e.shield
			"close": score = -d2
			_: score = e.progress()
		# Support towers spread their effect instead of re-hitting the same enemy.
		if wants_fresh:
			var affected := (s.has("poison_dps") and e.poison_time > 0.4) or (s.has("slow") and e.slow_time > 0.4)
			if not affected:
				score += 1000.0
		# keep the `count` highest scores, sorted, without sorting every enemy
		if picked.size() < count or score > scores[picked.size() - 1]:
			var i := picked.size()
			while i > 0 and scores[i - 1] < score:
				i -= 1
			picked.insert(i, e)
			scores.insert(i, score)
			if picked.size() > count:
				picked.pop_back()
				scores.pop_back()
	return picked


func _fire(t: SimTower, target: SimEnemy, s: Dictionary) -> void:
	var speed := float(s.projectile_speed)
	var kind := t.projectile()
	if speed <= 0.0:  # hitscan (beam)
		events.append({"t": "shot", "slot": t.slot, "kind": kind, "target": target.uid, "to": target.pos})
		_impact(target.pos, target, s, t.def.damage_type, t.def.targets_air, kind)
		return
	var p := Projectile.new()
	p.uid = _next_uid
	_next_uid += 1
	p.kind = kind
	p.pos = t.pos
	p.target_uid = target.uid
	p.target_pos = target.pos
	p.speed = speed
	p.stats = s
	p.damage_type = t.def.damage_type
	p.hits_air = t.def.targets_air
	projectiles.append(p)
	events.append({"t": "shot", "slot": t.slot, "kind": p.kind, "target": target.uid, "proj": p.uid})


func _update_projectiles(dt: float) -> void:
	var i := projectiles.size() - 1
	while i >= 0:
		var p := projectiles[i]
		var target: SimEnemy = _by_uid.get(p.target_uid)
		if target != null and target.alive:
			p.target_pos = target.pos
		else:
			target = null
		var to := p.target_pos - p.pos
		var move := p.speed * dt
		if to.length() <= move:
			p.pos = p.target_pos
			_impact(p.pos, target, p.stats, p.damage_type, p.hits_air, p.kind)
			projectiles.remove_at(i)
		else:
			p.pos += to.normalized() * move
		i -= 1


func _impact(at: Vector2, target: SimEnemy, s: Dictionary, dmg_type: String, hits_air: bool, kind: String) -> void:
	var splash := float(s.get("splash", 0.0))
	events.append({"t": "hit", "pos": at, "kind": kind, "splash": splash, "air": target != null and target.flying})
	if splash > 0.0:
		for e in enemies:
			if e.alive and (hits_air or not e.flying) and e.pos.distance_to(at) <= splash + float(e.def.radius):
				_apply_hit(e, s, dmg_type)
	elif target != null and target.alive:
		_apply_hit(target, s, dmg_type)


func _apply_hit(e: SimEnemy, s: Dictionary, dmg_type: String) -> void:
	if s.has("slow") and e.def.has("quench"):
		var q: Dictionary = e.def.quench
		if e.quench_time <= 0.0:
			e.quench_stacks = 0
		e.quench_stacks = mini(e.quench_stacks + 1, ceili((float(e.def.armor) - float(q.floor)) / float(q.per_hit) - 0.0001))
		e.quench_time = float(q.duration)
	if s.has("slow") and not e.def.get("slow_immune", false):
		var f := float(s.slow) * (1.0 - float(e.def.get("slow_resist", 0.0)))
		if f >= e.slow_factor:
			e.slow_factor = f
			e.slow_time = float(s.slow_duration)
	if s.has("poison_dps") and float(s.poison_dps) >= e.poison_dps * (1.0 if e.poison_time > 0.0 else 0.0):
		e.poison_dps = float(s.poison_dps)
		e.poison_time = float(s.poison_duration)
	var burn := float(s.get("burn_dps", 0.0)) * (1.0 - float(e.def.get("fire_resist", 0.0)))
	if s.has("burn_dps") and not e.def.get("burn_immune", false) and burn >= e.burn_dps * (1.0 if e.burn_time > 0.0 else 0.0):
		e.burn_dps = burn
		e.burn_time = float(s.burn_duration)
	damage_enemy(e, float(s.damage), dmg_type, float(s.get("armor_pierce", 0.0)))


func damage_enemy(e: SimEnemy, amount: float, dmg_type: String, pierce := 0.0) -> void:
	if not e.alive:
		return
	match dmg_type:
		"magic":
			amount *= 1.0 - float(e.def.magic_resist)
		"physical":
			if e.shield > 0.0:
				var absorbed := minf(e.shield, amount)
				e.shield -= absorbed
				amount -= absorbed
			amount *= 1.0 - e.armor() * (1.0 - pierce)
	if e.land_time > 0.0:
		amount *= float(e.def.landing.damage_taken)
	e.health -= amount
	if e.health <= 0.0:
		_kill(e)
	else:
		_check_split(e)


func _check_split(e: SimEnemy) -> void:
	if e.def.has("split") and e.splits_done < e.def.split.at.size() 			and e.health <= float(e.def.split.at[e.splits_done]) * e.max_health and e not in _pending_splits:
		_pending_splits.append(e)


func _update_strikes(dt: float) -> void:
	var i := _pending_strikes.size() - 1
	while i >= 0:
		var st := _pending_strikes[i]
		st.t -= dt
		if st.t <= 0.0:
			var a: Dictionary = st.def
			events.append({"t": "strike", "pos": st.pos, "radius": a.radius})
			for e in enemies:
				if e.alive and e.pos.distance_to(st.pos) <= float(a.radius) + float(e.def.radius):
					var cut := float(e.def.get("fire_resist", 0.0)) if a.get("fire", false) else 0.0
					damage_enemy(e, float(a.damage) * (1.0 - cut), a.damage_type)
			_pending_strikes.remove_at(i)
		i -= 1


func _kill(e: SimEnemy) -> void:
	e.alive = false
	e.health = 0.0
	var reward := int(e.def.reward)
	gold += reward
	stats.kills += 1
	stats.gold_earned += reward
	if e.def.get("boss", false):
		stats.boss_progress = e.progress()  # how far along its route the boss got (for balance)
	events.append({"t": "death", "uid": e.uid, "type": e.type_id, "reward": reward, "pos": e.pos})


func _leak(e: SimEnemy) -> void:
	e.alive = false
	var cost := int(e.def.leak)
	var absorbed := mini(cost, barrier_points)
	barrier_points -= absorbed
	cost -= absorbed
	lives = maxi(0, lives - cost)
	stats.leaks += 1
	events.append({"t": "leak", "uid": e.uid, "lost": cost, "absorbed": absorbed})


func _cleanup() -> void:
	var i := enemies.size() - 1
	while i >= 0:
		if not enemies[i].alive:
			_by_uid.erase(enemies[i].uid)
			enemies.remove_at(i)
		i -= 1


func _check_end() -> void:
	if lives <= 0:
		state = STATE_DEFEAT
		events.append({"t": "defeat"})
		return
	if state == STATE_WAVE and _pending_spawns.is_empty() and enemies.is_empty():
		var bonus := int(economy.wave_clear_bonus_base) + int(economy.wave_clear_bonus_per_wave) * wave_index
		if wave_index + 1 >= wave_count():
			state = STATE_VICTORY
			events.append({"t": "victory", "stars": stars()})
		else:
			state = STATE_BUILD
			gold += bonus
			stats.gold_earned += bonus
			events.append({"t": "wave_clear", "index": wave_index, "bonus": bonus})
