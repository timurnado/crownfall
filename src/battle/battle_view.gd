class_name BattleView
extends Node3D
## Presentation of a running SimWorld: unit/tower/projectile nodes and effects.
## Reads sim state and drains sim.events every frame; never changes the sim.

const FLY_ALTITUDE := 6.5
## Units are drawn larger than life so they stay readable from the strategy camera.
const UNIT_SCALE := 1.6
const MAX_FX := 48

var sim: SimWorld
var field: TerrainField
var selected_slot := -1

var _enemies: Dictionary = {}     # uid -> {type, pos, yaw, h, phase, walk, flash, hp}
var _dying: Array = []            # toppling units, still drawn by their batch
var _batches: Dictionary = {}     # enemy type -> UnitBatch
var _bars: UnitBatch              # every health bar, one draw call
var _towers: Dictionary = {}      # slot -> Node3D
## Every settled tower body baked into one mesh: a draw call per material for
## all towers together instead of per tower (towers rarely change).
var _tower_bodies: MeshInstance3D
var _merge_queued := false
var _merge_generation := 0
var last_merge_ms := 0.0  ## for tools/perf.gd
var _projectiles: Dictionary = {} # uid -> {node, start, total, arc, kind}
var _pools: Dictionary = {}
var _range_ring: MeshInstance3D
var _select_ring: MeshInstance3D
var _air_hint: MeshInstance3D
var _barrier: MeshInstance3D
var _ring_mesh: ArrayMesh
var _fx_count := 0


func setup(sim_world: SimWorld, terrain_field: TerrainField) -> void:
	sim = sim_world
	field = terrain_field
	var bar_mesh := QuadMesh.new()
	bar_mesh.size = Vector2(1.5, 0.2)
	var bar_mat := ShaderMaterial.new()
	bar_mat.shader = load("res://src/battle/healthbar.gdshader")
	bar_mat.render_priority = 5
	bar_mesh.material = bar_mat
	_bars = UnitBatch.new("")
	_bars.name = "HealthBars"
	_bars.multimesh.mesh = bar_mesh
	_bars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bars)
	_ring_mesh = _annulus(0.93, 1.0)
	_build_slots()
	_range_ring = _flat_ring(Color(1.0, 0.92, 0.6, 0.8))
	_select_ring = _flat_ring(Color(1.0, 0.85, 0.35, 0.95))
	_build_air_hint()
	_build_spawn_markers()
	_build_barrier()


# ------------------------------------------------------------------ world space helpers

func ground(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, field.walk_height(p.x, p.y) + lift, p.y)


func enemy_world_pos(e: SimEnemy) -> Vector3:
	return ground(e.pos, FLY_ALTITUDE if e.flying else 0.0)


func slot_world_pos(i: int) -> Vector3:
	return Vector3(field.slots[i].x, field.slot_height(i), field.slots[i].y)


# ------------------------------------------------------------------ static markers

static func _annulus(inner: float, outer: float, segs := 72) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := i * TAU / segs
		var a1 := (i + 1) * TAU / segs
		var p := [Vector3(cos(a0) * inner, 0, sin(a0) * inner), Vector3(cos(a0) * outer, 0, sin(a0) * outer),
			Vector3(cos(a1) * outer, 0, sin(a1) * outer), Vector3(cos(a1) * inner, 0, sin(a1) * inner)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p[k])
	return st.commit()


func _flat_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.disable_fog = true
	return m


func _flat_ring(color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	mi.material_override = _flat_material(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func _build_slots() -> void:
	var stone := MeshKit.pbr("wall", 0.5, Color(0.62, 0.61, 0.6))
	var a := MeshKit.Assembly.new()
	a.add(MeshKit.cyl(2.25, 2.4, 0.5, 16), MeshKit.at(Vector3(0, 0.05, 0)), stone)
	for i in 8:
		var ang := i * TAU / 8.0
		a.add(MeshKit.box(Vector3(0.5, 0.35, 0.35)), MeshKit.at(Vector3(cos(ang) * 2.05, 0.42, sin(ang) * 2.05), Vector3(0, -rad_to_deg(ang), 0)), stone)
	# Every plot is the same model: one MultiMesh, one draw call.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = a.bake()
	mm.instance_count = field.slots.size()
	for i in field.slots.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, slot_world_pos(i)))
	var plots := MultiMeshInstance3D.new()
	plots.name = "Plots"
	plots.multimesh = mm
	add_child(plots)


func _build_air_hint() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for id in sim.routes:
		var r: SimRoute = sim.routes[id]
		if not r.is_air:
			continue
		any = true
		var d := 0.0
		while d < r.length:
			var c := ground(r.position_at(d), 1.2)
			var dir := r.direction_at(d)
			var f := Vector3(dir.x, 0, dir.y) * 1.3
			var s := Vector3(-dir.y, 0, dir.x) * 0.5
			for v in [c - f - s, c - f + s, c + f, c - f - s]:
				st.add_vertex(v)
			st.add_vertex(c + f)
			st.add_vertex(c - f - s)
			d += 5.0
	if not any:
		return
	_air_hint = MeshInstance3D.new()
	_air_hint.mesh = st.commit()
	_air_hint.material_override = _flat_material(Color(0.75, 0.9, 1.0, 0.4))
	_air_hint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_air_hint)


func _build_spawn_markers() -> void:
	var wood := MeshKit.plain(Color(0.3, 0.22, 0.14), 0.9)
	var flag := MeshKit.plain(Color(0.7, 0.1, 0.08), 0.9)
	var a := MeshKit.Assembly.new()
	a.add(MeshKit.cyl(0.09, 0.09, 4.2, 5), MeshKit.at(Vector3(0, 2.1, 0)), wood)
	a.add(MeshKit.box(Vector3(1.5, 0.9, 0.05)), MeshKit.at(Vector3(0.8, 3.6, 0)), flag)
	var mesh := a.bake()
	var seen := {}
	for id in sim.routes:
		var r: SimRoute = sim.routes[id]
		var key := "%d,%d" % [int(r.points[0].x), int(r.points[0].y)]
		if r.is_air or seen.has(key):
			continue
		seen[key] = true
		var dir := r.direction_at(4.0)
		var p := r.position_at(4.0) + Vector2(-dir.y, dir.x) * 3.4
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = ground(p)
		add_child(mi)


func _build_barrier() -> void:
	var r: SimRoute = field.ground_routes[0]
	_barrier = MeshInstance3D.new()
	_barrier.mesh = MeshKit.sphere(7.0, 20)
	var m := MeshKit.plain(Color(0.5, 0.85, 1.0, 0.28), 0.1, 0.0, 0.8)
	_barrier.material_override = m
	_barrier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_barrier.position = ground(r.position_at(r.length - 1.0))
	_barrier.visible = false
	add_child(_barrier)


func show_range(center: Vector3, radius: float) -> void:
	_range_ring.visible = radius > 0.0
	_range_ring.position = center + Vector3(0, 0.6, 0)
	_range_ring.scale = Vector3(radius, 1, radius)


func select_slot(slot: int) -> void:
	selected_slot = slot
	_select_ring.visible = slot >= 0
	if slot >= 0:
		_select_ring.position = slot_world_pos(slot) + Vector3(0, 0.7, 0)
		_select_ring.scale = Vector3(2.9, 1, 2.9)


# ------------------------------------------------------------------ frame sync

func sync(delta: float) -> void:
	_sync_enemies(delta)
	_sync_projectiles()
	_barrier.visible = sim.barrier_time > 0.0
	if _air_hint:
		_air_hint.visible = sim.state == SimWorld.STATE_BUILD and _next_wave_has_air()


func _next_wave_has_air() -> bool:
	if sim.wave_index + 1 >= sim.wave_count():
		return false
	for g in sim.level.waves[sim.wave_index + 1].groups:
		if sim.routes[g.route].is_air:
			return true
	return false


func _sync_enemies(delta: float) -> void:
	var k := 1.0 - exp(-18.0 * delta)
	var t := Time.get_ticks_msec() * 0.001
	for e in sim.enemies:
		var n: Dictionary = _enemies.get(e.uid, {})
		if n.is_empty():
			continue
		var target := enemy_world_pos(e)
		var before: Vector3 = n.pos
		n.pos = before.lerp(target, k)
		var dir := e.route.direction_at(e.dist)
		n.yaw = lerp_angle(n.yaw, atan2(dir.x, dir.y), k * 0.6)
		var frozen := e.freeze_time > 0.0
		var xf := Transform3D(Basis(Vector3.UP, n.yaw).scaled(Vector3.ONE * UNIT_SCALE), n.pos)
		if e.flying:
			# Wings beat on their own clock; the body bobs and banks.
			if not frozen:
				n.phase = fposmod(n.phase + delta * 1.9, 1.0)
			xf.origin.y += sin(t * 3.0 + e.uid) * 0.35
			xf.basis = xf.basis * Basis(Vector3.BACK, sin(t * 2.0 + e.uid) * 0.12)
			n.walk = 0.0
		else:
			# The gait follows the ground actually covered, so slows, freezes and
			# game speed all show in the legs without extra cases.
			var moved := Vector2(n.pos.x - before.x, n.pos.z - before.z).length()
			n.phase = fposmod(n.phase + moved / (UnitModels.STRIDE_LENGTH * n.h_true * UNIT_SCALE), 1.0)
			var want := 0.0 if frozen or delta <= 0.0 else clampf(moved / delta / maxf(float(e.def.speed) * 0.4, 0.1), 0.0, 1.0)
			n.walk = lerpf(n.walk, want, 1.0 - exp(-10.0 * delta))
		var hp := e.health + e.shield
		if hp < float(n.hp) - 0.5:
			n.flash = 0.09
		n.hp = hp
		n.flash = maxf(0.0, float(n.flash) - delta)
		var status := 3.0 if frozen else (1.0 if e.slow_time > 0.0 else (4.0 if e.burn_time > 0.0 else (2.0 if e.poison_time > 0.0 else 0.0)))
		_batch(n.type).put(e.uid, xf, Color(n.phase, n.walk, status, 1.0 if n.flash > 0.0 else 0.0))
		var boss: bool = e.def.get("boss", false)
		if e.health < e.max_health or e.shield < e.max_shield or boss:
			var fill := Color(e.health / e.max_health, e.shield / e.max_shield if e.max_shield > 0.0 else 0.0, 1.0 if boss else 0.0, 0.0)
			_bars.put(e.uid, Transform3D(Basis.IDENTITY, n.pos + Vector3(0, n.h + 0.8, 0)), fill)
		else:
			_bars.drop(e.uid)
	_sync_dying(delta)
	for b in _batches.values():
		b.flush()
	_bars.flush()


## Topple backwards (flyers drop to the ground first), lie still, sink away.
func _sync_dying(delta: float) -> void:
	for i in range(_dying.size() - 1, -1, -1):
		var d: Dictionary = _dying[i]
		d.t += delta
		var fall := 0.45 if d.from_y > d.ground_y + 1.0 else 0.0
		var t: float = d.t
		var y: float = d.ground_y
		var tilt := 0.0
		if t < fall:
			var f := t / fall
			y = lerpf(d.from_y, d.ground_y, f * f)
		else:
			if not d.puffed:
				d.puffed = true
				puff(Vector3(d.pos.x, d.ground_y + 0.4, d.pos.z), Color(0.42, 0.37, 0.3), 10, 2.5, 0.25 * d.h)
			var f := clampf((t - fall) / 0.32, 0.0, 1.0)
			tilt = -PI * 0.47 * f * f
			var sink := t - fall - 0.32 - 0.6
			if sink > 0.0:
				var s := clampf(sink / 0.8, 0.0, 1.0)
				y -= d.h * 0.9 * s * s
			if sink >= 0.8:
				_batch(d.type).drop(d.key)
				_dying.remove_at(i)
				continue
		var basis := Basis(Vector3.UP, d.yaw) * Basis(Vector3.RIGHT, tilt)
		var xf := Transform3D(basis.scaled(Vector3.ONE * UNIT_SCALE), Vector3(d.pos.x, y, d.pos.z))
		_batch(d.type).put(d.key, xf, Color(d.phase, 0.0, 0.0, 1.0 if t < fall + 0.02 else 0.0))


func _batch(type_id: String) -> UnitBatch:
	if not _batches.has(type_id):
		var b := UnitBatch.new(type_id)
		add_child(b)
		_batches[type_id] = b
	return _batches[type_id]


func _sync_projectiles() -> void:
	var live := {}
	for p in sim.projectiles:
		live[p.uid] = true
		var rec: Dictionary = _projectiles.get(p.uid, {})
		if rec.is_empty():
			continue
		var node: Node3D = rec.node
		var target: SimEnemy = sim.enemy_by_uid(p.target_uid)
		if target != null:
			rec.end_y = enemy_world_pos(target).y + UnitModels.height(target.type_id) * 0.55
		var remaining := p.pos.distance_to(p.target_pos)
		var f := clampf(1.0 - remaining / maxf(rec.total, 0.01), 0.0, 1.0)
		var pos := Vector3(p.pos.x, lerpf(rec.start.y, rec.end_y, f) + sin(f * PI) * rec.arc, p.pos.y)
		var step := pos - node.position
		# look_at fails when the step is (almost) vertical, e.g. at the top of a lob.
		if step.length_squared() > 0.0001 and absf(step.normalized().y) < 0.995:
			node.look_at_from_position(pos, pos + step, Vector3.UP)
		node.position = pos
	for uid in _projectiles.keys():
		if not live.has(uid):
			_release(_projectiles[uid].kind, _projectiles[uid].node)
			_projectiles.erase(uid)


# ------------------------------------------------------------------ events

func _on_event(ev: Dictionary) -> void:
	match ev.t:
		"spawn": _spawn_enemy(sim.enemy_by_uid(ev.uid))
		"death":
			_remove_enemy(ev.uid, true)
			float_text(ground(ev.pos, 2.4), "+%d" % ev.reward, Color(1.0, 0.85, 0.3))
		"leak":
			_remove_enemy(ev.uid, false)
			var r: SimRoute = field.ground_routes[0]
			var gate := ground(r.position_at(r.length), 2.0)
			if ev.lost > 0:
				ring(gate, 6.0, Color(1.0, 0.2, 0.15), 0.6)
				float_text(gate + Vector3(0, 3, 0), "-%d" % ev.lost, Color(1.0, 0.3, 0.25), 1.6)
			else:
				ring(gate, 7.0, Color(0.5, 0.85, 1.0), 0.5)
		"tower_built", "tower_upgraded":
			_rebuild_tower(ev.slot)
			puff(slot_world_pos(ev.slot) + Vector3(0, 1.0, 0), Color(0.75, 0.7, 0.62), 18, 4.0, 0.45)
		"tower_sold":
			if _towers.has(ev.slot):
				_towers[ev.slot].queue_free()
				_towers.erase(ev.slot)
			puff(slot_world_pos(ev.slot) + Vector3(0, 1.0, 0), Color(0.75, 0.7, 0.62), 14, 3.0, 0.4)
		"shot": _on_shot(ev)
		"hit": _on_hit(ev)
		"heal", "rally":
			var src := sim.enemy_by_uid(ev.uid)
			if src:
				ring(enemy_world_pos(src) + Vector3(0, 0.4, 0), ev.radius, Color(0.4, 1.0, 0.45) if ev.t == "heal" else Color(1.0, 0.3, 0.2), 0.7)
		"suppress":
			if _towers.has(ev.slot):
				puff(_towers[ev.slot].position + Vector3(0, 4.0, 0), Color(0.9, 0.8, 0.3), 8, 2.5, 0.25)
		"ability": _on_ability(ev)
		"strike":
			var c := ground(ev.pos, 0.4)
			ring(c, ev.radius, Color(1.0, 0.55, 0.15), 0.55)
			puff(c + Vector3(0, 0.6, 0), Color(1.0, 0.5, 0.12), 46, 11.0, 0.9)
			puff(c + Vector3(0, 0.6, 0), Color(0.25, 0.22, 0.2), 30, 6.0, 1.2)
			_flash(c + Vector3(0, 3, 0), Color(1.0, 0.6, 0.25), 26.0)


func _spawn_enemy(e: SimEnemy) -> void:
	if e == null:
		return
	var h_true := UnitModels.height(e.type_id)
	_enemies[e.uid] = {"type": e.type_id, "pos": enemy_world_pos(e), "yaw": 0.0, "h": h_true * UNIT_SCALE, "h_true": h_true,
		"phase": randf(), "walk": 0.0, "flash": 0.0, "hp": e.health + e.shield}


func _remove_enemy(uid: int, killed: bool) -> void:
	if not _enemies.has(uid):
		return
	var n: Dictionary = _enemies[uid]
	_enemies.erase(uid)
	_bars.drop(uid)
	var batch := _batch(n.type)
	batch.drop(uid)
	if killed:
		var key := -uid - 1  # dying units keep a slot under their own key
		_dying.append({"key": key, "type": n.type, "pos": n.pos, "yaw": n.yaw, "h": n.h, "phase": n.phase,
			"from_y": n.pos.y, "ground_y": field.walk_height(n.pos.x, n.pos.z), "t": 0.0, "puffed": false})
		_sync_dying(0.0)
	batch.flush()
	_bars.flush()


func _rebuild_tower(slot: int) -> void:
	if _towers.has(slot):
		_towers[slot].queue_free()
	var t: SimTower = sim.towers[slot]
	var node := TowerModels.build(t.type_id, t.level, t.branch)
	node.position = slot_world_pos(slot) + Vector3(0, 0.25, 0)
	node.rotation.y = fposmod(slot * 1.7, TAU) if t.type_id in ["archer", "venom"] else 0.0
	add_child(node)
	_towers[slot] = node
	node.set_meta("popping", true)
	_merge_tower_bodies()  # drops the old body of this slot, if any
	node.scale = Vector3(1, 0.3, 1)
	var tw := node.create_tween()  # dies with the node if it is rebuilt again mid-pop
	tw.tween_property(node, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		node.set_meta("popping", false)
		_merge_tower_bodies())


## Rebuilds at most once per frame, however many towers changed. The bake runs
## on a worker thread (tens of ms on a phone); until it lands, new towers show
## their own body, so nothing pops or hitches.
func _merge_tower_bodies() -> void:
	if not _merge_queued:
		_merge_queued = true
		_start_tower_merge.call_deferred()


func _start_tower_merge() -> void:
	_merge_queued = false
	if _tower_bodies == null:
		_tower_bodies = MeshInstance3D.new()
		_tower_bodies.name = "TowerBodies"
		add_child(_tower_bodies)
	_merge_generation += 1
	var parts := []
	var bodies: Array[MeshInstance3D] = []
	for slot in _towers:
		var node: Node3D = _towers[slot]
		var body := node.get_node_or_null("Body") as MeshInstance3D
		if body == null or node.get_meta("popping", false) or node.is_queued_for_deletion():
			continue
		parts.append([body.mesh, node.transform * body.transform])
		bodies.append(body)
	var gen := _merge_generation
	WorkerThreadPool.add_task(func():
		var t0 := Time.get_ticks_usec()
		var merge := MeshKit.Merge.new()
		for part in parts:
			merge.add(part[0], part[1])
		var mesh := merge.bake()
		_finish_tower_merge.call_deferred(gen, mesh, bodies, (Time.get_ticks_usec() - t0) / 1000.0))


func _finish_tower_merge(gen: int, mesh: ArrayMesh, bodies: Array[MeshInstance3D], ms: float) -> void:
	if gen != _merge_generation or not is_inside_tree():
		return  # a newer merge is on its way
	_tower_bodies.mesh = mesh
	for body in bodies:
		if is_instance_valid(body):
			body.visible = false
	last_merge_ms = ms


func _muzzle(slot: int) -> Vector3:
	var t: SimTower = sim.towers.get(slot)
	if t == null:
		return slot_world_pos(slot) + Vector3(0, 4, 0)
	return slot_world_pos(slot) + Vector3(0, TowerModels.muzzle_height(t.type_id, t.level, t.branch), 0)


func _on_shot(ev: Dictionary) -> void:
	var from := _muzzle(ev.slot)
	var target: SimEnemy = sim.enemy_by_uid(ev.target)
	var to := enemy_world_pos(target) + Vector3(0, UnitModels.height(target.type_id) * 0.55, 0) if target else from
	if _towers.has(ev.slot):
		var head: Node3D = _towers[ev.slot].get_node_or_null("Head")
		if head:
			head.rotation.y = atan2(to.x - from.x, to.z - from.z) - _towers[ev.slot].rotation.y
	if not ev.has("proj"):  # hitscan beam
		_beam(from, to, Color(0.8, 0.5, 1.0))
		return
	var node := _acquire(ev.kind)
	node.position = from
	var arc := 0.0
	if ev.kind in ["shell", "vial", "fireball"]:
		arc = 3.5
	elif ev.kind == "mortar":
		arc = 11.0  # lobbed high over walls and trees
	elif ev.kind == "frost":
		arc = 1.2
	_projectiles[ev.proj] = {"node": node, "start": from, "end_y": to.y, "kind": ev.kind, "arc": arc,
		"total": Vector2(from.x, from.z).distance_to(Vector2(to.x, to.z))}
	if ev.kind in ["shell", "mortar"]:
		puff(from, Color(0.8, 0.78, 0.74), 12 if ev.kind == "mortar" else 8, 3.5, 0.55 if ev.kind == "mortar" else 0.4)
	elif ev.kind == "fireball":
		puff(from, Color(1.0, 0.55, 0.2), 8, 3.0, 0.4)


func _on_hit(ev: Dictionary) -> void:
	var c := ground(ev.pos, (FLY_ALTITUDE if ev.air else 0.0) + 0.5)
	match ev.kind:
		"shell":
			ring(c, ev.splash, Color(1.0, 0.7, 0.3), 0.35)
			puff(c, Color(1.0, 0.62, 0.22), 12, 7.0, 0.9)
			debris(c, Color(0.36, 0.29, 0.22), 14, 11.0, 0.45)
			smoke(c + Vector3(0, 0.8, 0), Color(0.5, 0.48, 0.45), 6, 3.4, 1.8)
		"mortar":
			ring(c, ev.splash, Color(1.0, 0.68, 0.28), 0.45)
			puff(c, Color(1.0, 0.6, 0.2), 18, 9.0, 1.2)
			debris(c, Color(0.34, 0.27, 0.2), 20, 14.0, 0.55)
			smoke(c + Vector3(0, 1.0, 0), Color(0.46, 0.44, 0.41), 8, 4.4, 2.2)
			_flash(c + Vector3(0, 2, 0), Color(1.0, 0.65, 0.3), 14.0)
		"fireball":
			ring(c, ev.splash, Color(1.0, 0.45, 0.12), 0.4)
			fire_burst(c, 1.7)
			shards(c, Color(1.0, 0.6, 0.15), 12, 7.0, 0.6)
			smoke(c + Vector3(0, 0.8, 0), Color(0.3, 0.26, 0.22), 5, 3.0, 1.6)
		"snipe":
			puff(c + Vector3(0, 0.5, 0), Color(0.9, 0.85, 0.7), 6, 3.0, 0.3)
		"frost":
			ring(c, ev.splash, Color(0.6, 0.88, 1.0), 0.4)
			shards(c, Color(0.75, 0.94, 1.0), 16, 9.0, 1.0)
			puff(c, Color(0.85, 0.96, 1.0), 12, 3.5, 0.7)
		"vial":
			ring(c, ev.splash, Color(0.5, 0.95, 0.3), 0.45)
			shards(c, Color(0.5, 1.0, 0.25), 12, 6.5, 0.7)
			smoke(c + Vector3(0, 0.4, 0), Color(0.42, 0.78, 0.2), 5, 2.8, 1.5)
		"beam":
			puff(c + Vector3(0, 0.5, 0), Color(0.8, 0.5, 1.0), 6, 3.0, 0.25)
		_:
			puff(c + Vector3(0, 0.4, 0), Color(0.7, 0.62, 0.5), 4, 2.0, 0.18)


func _on_ability(ev: Dictionary) -> void:
	match ev.id:
		"meteor":
			var to := ground(ev.pos, 0.5)
			var rock := MeshInstance3D.new()
			rock.mesh = MeshKit.blob(1.3, 0.3, 71.0, 8)
			rock.material_override = MeshKit.plain(Color(1.0, 0.45, 0.1), 0.5, 0.0, 3.0)
			rock.position = to + Vector3(-14, 42, -10)
			add_child(rock)
			rock.add_child(_meteor_tail())
			var fall := float(sim.ability_defs.meteor.delay)
			var tw := create_tween().set_parallel()
			tw.tween_property(rock, "position", to, fall).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(rock, "rotation", Vector3(5.0, 3.0, 2.0), fall)
			tw.chain().tween_callback(rock.queue_free)
			ring(to, float(sim.ability_defs.meteor.radius), Color(1.0, 0.4, 0.1), float(sim.ability_defs.meteor.delay), false)
		"frost_nova":
			var c := ground(ev.pos, 0.5)
			ring(c, float(sim.ability_defs.frost_nova.radius), Color(0.65, 0.9, 1.0), 0.7)
			puff(c + Vector3(0, 1, 0), Color(0.85, 0.96, 1.0), 40, 9.0, 0.5)
		"barrier":
			ring(_barrier.position, 7.5, Color(0.5, 0.85, 1.0), 0.8)


# ------------------------------------------------------------------ pooled projectiles

func _acquire(kind: String) -> Node3D:
	var pool: Array = _pools.get(kind, [])
	if not pool.is_empty():
		var n: Node3D = pool.pop_back()
		n.visible = true
		return n
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match kind:
		"arrow":
			mi.mesh = MeshKit.box(Vector3(0.07, 0.07, 1.1))
			mi.material_override = MeshKit.plain(Color(0.85, 0.8, 0.65), 0.8)
			mi.add_child(_streak(0.4, 3.2, 0.09))
		"bolt":
			mi.mesh = MeshKit.box(Vector3(0.14, 0.14, 2.4))
			mi.material_override = MeshKit.plain(Color(0.4, 0.3, 0.2), 0.7)
			mi.add_child(_streak(1.0, 4.5, 0.16))
		"snipe":
			mi.mesh = MeshKit.box(Vector3(0.09, 0.09, 1.6))
			mi.material_override = MeshKit.plain(Color(0.9, 0.85, 0.7), 0.8)
			mi.add_child(_streak(0.6, 6.5, 0.12))
		"shell":
			mi.mesh = MeshKit.sphere(0.34, 8)
			mi.material_override = MeshKit.plain(Color(0.1, 0.1, 0.11), 0.4, 0.8)
		"mortar":
			mi.mesh = MeshKit.sphere(0.5, 10)
			mi.material_override = MeshKit.plain(Color(0.1, 0.1, 0.11), 0.4, 0.8)
		"fireball":
			mi.mesh = MeshKit.sphere(0.38, 8)
			mi.material_override = MeshKit.plain(Color(1.0, 0.36, 0.06), 0.5, 0.0, 1.4)
			mi.add_child(_fire_trail())
		"frost":
			mi.mesh = MeshKit.sphere(0.32, 8)
			mi.material_override = MeshKit.plain(Color(0.6, 0.88, 1.0), 0.2, 0.0, 2.0)
		_:
			mi.mesh = MeshKit.sphere(0.28, 8)
			mi.material_override = MeshKit.plain(Color(0.45, 0.9, 0.25), 0.3, 0.0, 1.5)
	add_child(mi)
	return mi


func _release(kind: String, node: Node3D) -> void:
	node.visible = false
	if not _pools.has(kind):
		_pools[kind] = []
	_pools[kind].append(node)


# ------------------------------------------------------------------ effects

func ring(center: Vector3, radius: float, color: Color, time: float, expand := true) -> void:
	if _fx_count >= MAX_FX:
		return
	_fx_count += 1
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	mi.material_override = _flat_material(Color(color.r, color.g, color.b, 0.85))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = center
	mi.scale = Vector3.ONE * radius * (0.15 if expand else 1.0)
	add_child(mi)
	var tw := create_tween().set_parallel()
	if expand:
		tw.tween_property(mi, "scale", Vector3.ONE * radius, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mi, "transparency", 1.0, time).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func(): mi.queue_free(); _fx_count -= 1)


func puff(center: Vector3, color: Color, amount: int, speed: float, size: float) -> void:
	if _fx_count >= MAX_FX:
		return
	_fx_count += 1
	var p := CPUParticles3D.new()
	var mesh := MeshKit.sphere(0.5, 4)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p.mesh = mesh
	p.material_override = mat
	p.amount = amount
	p.lifetime = 0.6
	p.one_shot = true
	p.explosiveness = 0.92
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6.0, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	p.position = center
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	get_tree().create_timer(0.9, false).timeout.connect(func(): p.queue_free(); _fx_count -= 1)


## A fading speed streak behind a projectile (+Z is behind after look_at).
func _streak(from_z: float, length: float, width: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in [Vector3.RIGHT, Vector3.UP]:  # two crossed ribbons: visible from any side
		var a: Vector3 = axis * width
		for v in [[-a, from_z, 0.6], [a, from_z, 0.6], [Vector3.ZERO, from_z + length, 0.0]]:
			st.set_color(Color(1.0, 0.95, 0.8, v[2]))
			st.add_vertex(v[0] + Vector3(0, 0, v[1]))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _fx_material("streak")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Shared particle materials; the particle colour comes in as vertex colour.
var _fx_mats: Dictionary = {}

func _fx_material(kind: String) -> Material:
	if _fx_mats.has(kind):
		return _fx_mats[kind]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	match kind:
		"streak":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"debris":
			m.roughness = 0.9
		"shard":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"smoke", "fire":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_texture = load("res://assets/textures/smoke_puff.png")
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			if kind == "fire":
				m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_fx_mats[kind] = m
	return m


func _particles(center: Vector3, amount: int, lifetime: float, kind: String, mesh: Mesh) -> CPUParticles3D:
	_fx_count += 1
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.material_override = _fx_material(kind)
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.9
	p.position = center
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	get_tree().create_timer(lifetime + 0.3, false).timeout.connect(func(): p.queue_free(); _fx_count -= 1)
	return p


static func _curve(points: Array) -> Curve:
	var c := Curve.new()
	for pt in points:
		c.add_point(Vector2(pt[0], pt[1]))
	return c


## Chunks of earth and stone thrown out and falling back (lit, tumbling).
func debris(center: Vector3, color: Color, amount: int, speed: float, size: float) -> void:
	if _fx_count >= MAX_FX:
		return
	var p := _particles(center, amount, 0.9, "debris", MeshKit.box(Vector3.ONE))
	p.color = color
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -24.0, 0)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.particle_flag_rotate_y = true
	p.scale_amount_min = size * 0.5
	p.scale_amount_max = size * 1.3
	p.scale_amount_curve = _curve([[0.0, 1.0], [0.8, 1.0], [1.0, 0.0]])


## Slow, rising, spreading smoke that lingers after the blast.
func smoke(center: Vector3, color: Color, amount: int, size: float, lifetime: float) -> void:
	if _fx_count >= MAX_FX:
		return
	var p := _particles(center, amount, lifetime, "smoke", _quad())
	p.explosiveness = 0.75
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	p.direction = Vector3.UP
	p.spread = 40.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.9, 0)
	p.damping_min = 0.5
	p.damping_max = 1.0
	p.angle_max = 360.0
	p.scale_amount_min = size * 0.7
	p.scale_amount_max = size * 1.1
	p.scale_amount_curve = _curve([[0.0, 0.5], [1.0, 1.0]])
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color, 0.0))
	ramp.add_point(0.15, Color(color, 0.7))
	ramp.set_color(ramp.get_point_count() - 1, Color(color, 0.0))
	p.color_ramp = ramp


## Bright splinters flying outward (ice, venom droplets), stretched along their flight.
func shards(center: Vector3, color: Color, amount: int, speed: float, size: float) -> void:
	if _fx_count >= MAX_FX:
		return
	var p := _particles(center, amount, 0.55, "shard", MeshKit.box(Vector3(0.12, 0.6, 0.12)))
	p.color = color
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -14.0, 0)
	p.particle_flag_align_y = true
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.2
	p.scale_amount_curve = _curve([[0.0, 1.0], [0.6, 0.9], [1.0, 0.0]])


## A burst of flame quads (fire bomb hits): additive, rising, short.
func fire_burst(center: Vector3, size: float) -> void:
	if _fx_count >= MAX_FX:
		return
	var p := _particles(center + Vector3(0, 0.5, 0), 22, 0.8, "fire", _quad())
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.2 * size
	p.direction = Vector3.UP
	p.spread = 30.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, 3.0, 0)
	p.angle_max = 360.0
	p.scale_amount_min = 1.4 * size
	p.scale_amount_max = 2.4 * size
	p.scale_amount_curve = _curve([[0.0, 0.6], [1.0, 1.0]])
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.95, 0.45, 0.1, 0.8))
	ramp.add_point(0.4, Color(0.8, 0.22, 0.04, 0.6))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.15, 0.08, 0.05, 0.0))
	p.color_ramp = ramp


## Small flame trail behind a fire bomb in flight (pooled with the projectile).
func _fire_trail() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _quad()
	p.material_override = _fx_material("fire")
	p.amount = 18
	p.lifetime = 0.35
	p.local_coords = false
	p.gravity = Vector3(0, 1.5, 0)
	p.initial_velocity_max = 0.5
	p.angle_max = 360.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 0.9
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.5, 0.12, 0.8))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.3, 0.12, 0.05, 0.0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = true
	return p


## Fire and smoke streaming off the falling meteor (a world-space trail).
func _meteor_tail() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _quad()
	p.material_override = _fx_material("fire")
	p.amount = 72
	p.lifetime = 0.7
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.9
	p.gravity = Vector3(0, 2.0, 0)
	p.initial_velocity_max = 1.0
	p.angle_max = 360.0
	p.scale_amount_min = 1.3
	p.scale_amount_max = 2.1
	p.scale_amount_curve = _curve([[0.0, 0.5], [1.0, 1.0]])
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.4, 0.95))
	ramp.add_point(0.35, Color(1.0, 0.4, 0.08, 0.7))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.2, 0.17, 0.15, 0.0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = true
	return p


var _quad_mesh: QuadMesh

func _quad() -> QuadMesh:
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
		_quad_mesh.size = Vector2(2.0, 2.0)
	return _quad_mesh


func float_text(at: Vector3, text: String, color: Color, size := 1.0) -> void:
	if _fx_count >= MAX_FX:
		return
	_fx_count += 1
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0011 * size
	l.font_size = 40
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.position = at
	add_child(l)
	var tw := create_tween().set_parallel()
	tw.tween_property(l, "position", at + Vector3(0, 2.5, 0), 0.8).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func(): l.queue_free(); _fx_count -= 1)


func _beam(from: Vector3, to: Vector3, color: Color) -> void:
	var d := to - from
	if d.length_squared() < 0.01 or absf(d.normalized().y) > 0.995:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = MeshKit.box(Vector3(0.16, 0.16, 1.0))
	mi.material_override = MeshKit.plain(color, 0.2, 0.0, 3.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.look_at_from_position((from + to) * 0.5, to, Vector3.UP)
	mi.scale = Vector3(1, 1, from.distance_to(to))
	var tw := create_tween()
	tw.tween_property(mi, "scale:x", 0.05, 0.16)
	tw.parallel().tween_property(mi, "scale:y", 0.05, 0.16)
	tw.tween_callback(mi.queue_free)


func _flash(at: Vector3, color: Color, light_range: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 6.0
	light.omni_range = light_range
	light.position = at
	add_child(light)
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.45)
	tw.tween_callback(light.queue_free)
