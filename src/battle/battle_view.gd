class_name BattleView
extends Node3D
## Presentation of a running SimWorld: unit/tower/projectile nodes and effects.
## Reads sim state and drains sim.events every frame; never changes the sim.

const FLY_ALTITUDE := 6.5
## Units are drawn larger than life so they stay readable from the strategy camera.
const UNIT_SCALE := 1.6
## Floating texts, beams and flash lights are nodes (a draw call or a light
## each): a fixed pool per quality preset is made at setup and reused, so a busy
## wave neither adds nor frees nodes. `particles` scales every burst's count and
## each FxBatch's cap (simultaneous particles per look).
const FX_BUDGET := {
	"low": {"lights": 2, "beams": 6, "texts": 8, "particles": 0.5},
	"medium": {"lights": 3, "beams": 8, "texts": 10, "particles": 0.65},
	"high": {"lights": 8, "beams": 16, "texts": 12, "particles": 1.0},
}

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
## Turning heads (ballista, cannon...) of settled towers: one MultiMesh per head
## look ("type|level|branch") instead of a node each. slot -> [look, index].
var _head_batches := {}
var _head_of := {}
var _merge_generation := 0
## WorkerThreadPool tasks not yet waited on: every task must be, or the engine
## crashes on quit.
var _merge_tasks: Array[int] = []
var last_merge_ms := 0.0  ## for tools/perf.gd
var _projectiles: Dictionary = {} # uid -> {kind, start, end_y, arc, total, pos, basis, trail}
var _proj_batches: Dictionary = {}  # projectile look (and look + ":streak") -> MultiMeshInstance3D
var _fx: Dictionary = {}            # effect look -> FxBatch
var _range_ring: MeshInstance3D
var _select_ring: MeshInstance3D
var _air_hint: MeshInstance3D
var _barrier: MeshInstance3D
var _ring_mesh: ArrayMesh
var _iced: Dictionary = {}          # slot -> ice crust node over a tower hit by a breath
var _budget: Dictionary = FX_BUDGET.medium
var _lights: Array[OmniLight3D] = []
var _beams: Array[MeshInstance3D] = []
var _texts: Array[Label3D] = []
var _next_light := 0
var _next_beam := 0
var _next_text := 0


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
	_build_fx_pools()
	if sim.maze == null:
		_build_slots()
	_range_ring = _flat_ring(Color(1.0, 0.92, 0.6, 0.8))
	_select_ring = _flat_ring(Color(1.0, 0.85, 0.35, 0.95))
	_build_air_hint()
	_build_spawn_markers()
	_build_barrier()
	if sim.maze:
		_build_field()


# ------------------------------------------------------------------ world space helpers

func ground(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, field.walk_height(p.x, p.y) + lift, p.y)


func enemy_world_pos(e: SimEnemy) -> Vector3:
	if not e.flying:
		return ground(e.pos)
	return ground(e.pos, FLY_ALTITUDE + (DRAGON_LIFT if e.def.has("flight") else 0.0))


## Big flyers (enemy def `flight`) cruise above the harpies.
const DRAGON_LIFT := 2.5
## A flight boss arrives in a long dive from up here, this far back along its line.
const DIVE_HEIGHT := 26.0
const DIVE_BACK := 18.0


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
	# plots stay bare stone in the snow, so an empty one is easy to find
	for i in mm.mesh.get_surface_count():
		var m := mm.mesh.surface_get_material(i) as ShaderMaterial
		if m:
			m = m.duplicate()
			m.set_shader_parameter("snow_amount", 0.0)
			mm.mesh.surface_set_material(i, m)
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
	for r: SimRoute in sim.routes.values() + sim.air_routes.values():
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

## The sim steps 30 times a second and the screen draws 60 or more: everything
## that moves is drawn between the last two steps (`_alpha` 0..1 of the way), or
## it would stand still every other frame (tools/motion_check.tscn).
const SIM_STEP := 1.0 / 30.0  # seconds
var _alpha := 1.0
var _speed := 1.0

## Called right before the last sim step of a frame: remembers where all is.
func snapshot() -> void:
	for e in sim.enemies:
		var n: Dictionary = _enemies.get(e.uid, {})
		if not n.is_empty():
			n.prev = enemy_world_pos(e)
	for p in sim.projectiles:
		var rec: Dictionary = _projectiles.get(p.uid, {})
		if not rec.is_empty():
			rec.prev = p.pos


func sync(delta: float, alpha := 1.0, speed := 1.0) -> void:
	_alpha = alpha
	_speed = speed
	_sync_enemies(delta)
	_sync_projectiles()
	_sync_towers(delta)
	_barrier.visible = sim.barrier_time > 0.0
	if _air_hint:
		_air_hint.visible = sim.state == SimWorld.STATE_BUILD and _next_wave_has_air()
	if _grid:
		_sync_field(delta)


func _next_wave_has_air() -> bool:
	if sim.wave_index + 1 >= sim.wave_count():
		return false
	for g in sim.level.waves[sim.wave_index + 1].groups:
		if sim.group_is_air(g):
			return true
	return false


## Units only go into their batch while near the view: a MultiMesh draws every
## instance it holds, so at near zoom the crowd off screen would still cost
## triangles. Units use their low-detail meshes from LOD_ZOOM (zoom fraction,
## 0 near, 1 widest; a unit is ~30 px tall there), and closer in only while the
## crowd on screen would cost more than the quality preset's `unit_tris`
## (back to full detail below 80 % of it, so it does not flicker).
const LOD_ZOOM := 0.8
var _low_detail := false
const VIEW_MARGIN := 6.0  # metres beyond the frustum still drawn (shadows reach in)
var _frustum: Array[Plane] = []


func _in_view(p: Vector3) -> bool:
	for plane in _frustum:
		if plane.distance_to(p) > VIEW_MARGIN:
			return false
	return true


func _update_view_lod() -> void:
	_frustum.clear()
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	if c == null:
		return
	_frustum.assign(c.get_frustum())
	var rig := c.get_parent() as StrategyCamera
	var cost := 0
	for b in _batches.values():
		cost += b.full_cost()
	var budget := float(WorldBuilder.QUALITY[WorldBuilder.quality].unit_tris)
	_low_detail = cost > budget or (_low_detail and cost > budget * 0.8)
	var far := rig != null and rig.distance >= lerpf(rig.min_distance, rig.max_distance, LOD_ZOOM)
	var shadows := not (_low_detail and WorldBuilder.quality == "medium")
	for b in _batches.values():
		b.set_low_detail(_low_detail or far)
		b.set_shadow(shadows)


func _sync_enemies(delta: float) -> void:
	_update_view_lod()
	var k := 1.0 - exp(-18.0 * delta)
	var t := Time.get_ticks_msec() * 0.001
	for e in sim.enemies:
		var n: Dictionary = _enemies.get(e.uid, {})
		if n.is_empty():
			continue
		var target: Vector3 = (n.prev as Vector3).lerp(enemy_world_pos(e), _alpha)
		var before: Vector3 = n.pos
		n.pos = before.lerp(target, k)
		var glider: bool = e.def.has("flight")
		if glider:
			# Height eases slowly (the dive in, coming down to land, taking off);
			# during the dive the whole glide is slow.
			var slow := 1.0 - exp(-1.6 * delta)
			n.dive = maxf(0.0, float(n.dive) - delta)
			if n.dive > 0.0:
				n.pos = before.lerp(target, slow)
			n.pos.y = lerpf(before.y, target.y, slow)
			if not e.flying:
				_ground_dust(e, n, delta)
		if e.emerge_time > 0.0:
			n.pos = _emerge_pos(e, n.h)
			_emerge_fx(e, n, delta)
		if e.aura_time > 0.0:
			_aura_fx(e, n, delta)
		var dir := e.route.direction_at(e.dist)
		if glider:
			var step := Vector2(n.pos.x - before.x, n.pos.z - before.z)
			if step.length() > 0.002:
				dir = step.normalized()  # faces where it swings, not along the straight line
		n.yaw = lerp_angle(n.yaw, atan2(dir.x, dir.y), k * (0.25 if glider else 0.6))
		var frozen := e.freeze_time > 0.0
		var xf := Transform3D(Basis(Vector3.UP, n.yaw).scaled(Vector3.ONE * UNIT_SCALE), n.pos)
		if glider and not e.flying:
			# On the ground: wings half spread, beating slowly, no walk.
			n.phase = fposmod(n.phase + delta * 0.3, 1.0)
			n.walk = 0.0
		elif e.flying:
			# Wings beat on their own clock; the body bobs and banks.
			if not frozen:
				n.phase = fposmod(n.phase + delta * 1.9, 1.0)
			if glider:
				# Slow, heavy wing beats (the generic flap above is undone to 0.8 a second);
				# it banks into its swings.
				if not frozen:
					n.phase = fposmod(n.phase - delta * 1.1, 1.0)
				var turn := angle_difference(n.yaw, atan2(dir.x, dir.y))
				xf.origin.y += sin(t * 1.3 + e.uid) * 0.5
				xf.basis = xf.basis * Basis(Vector3.BACK, clampf(-turn * 2.0, -0.45, 0.45))
			else:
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
		# A blow flashes and staggers the unit. Poison and fire drain a little every
		# step: that is no blow (it kept poisoned units flashing white all the time).
		var hp := e.health + e.shield
		var drain := ((e.poison_dps if e.poison_time > 0.0 else 0.0) + (e.burn_dps if e.burn_time > 0.0 else 0.0)) * (delta * _speed + SIM_STEP)
		if hp < float(n.hp) - 0.5 - drain:
			n.flash = HIT_FLASH
			if n.flinch < 0.15:
				n.flinch = 1.0
		n.hp = hp
		n.flash = maxf(0.0, float(n.flash) - delta)
		var boss: bool = e.def.get("boss", false)
		if n.flinch > 0.0:
			n.flinch = maxf(0.0, float(n.flinch) - delta * 5.0)
			if not boss and not frozen:
				var blow := sin(float(n.flinch) * PI)
				xf.basis = xf.basis * Basis(Vector3.RIGHT, -0.2 * blow)
				xf = xf.scaled_local(Vector3(1.0 + 0.05 * blow, 1.0 - 0.07 * blow, 1.0 + 0.05 * blow))
		if n.grow < 1.0:  # strides out of the haze at the entrance instead of popping in
			n.grow = minf(1.0, float(n.grow) + delta * 3.5 * _speed)
			xf = xf.scaled_local(Vector3.ONE * lerpf(0.25, 1.0, ease(float(n.grow), 0.4)))
		var status := 3.0 if frozen else (5.0 if e.quenched() else (1.0 if e.slow_time > 0.0 else (4.0 if e.burn_time > 0.0 else (2.0 if e.poison_time > 0.0 else 0.0))))
		if not _in_view(n.pos + Vector3(0, n.h * 0.5, 0)):
			_batch(n.type).drop(e.uid)
			_bars.drop(e.uid)
			continue
		_batch(n.type).put(e.uid, xf, Color(n.phase, n.walk, status, float(n.flash) / HIT_FLASH))
		if e.health < e.max_health or e.shield < e.max_shield or boss:
			# bars drain, they do not jump
			var kb := 1.0 - exp(-14.0 * delta)
			n.bar = lerpf(n.bar, e.health / e.max_health, kb)
			n.bar_s = lerpf(n.bar_s, e.shield / e.max_shield if e.max_shield > 0.0 else 0.0, kb)
			var fill := Color(n.bar, n.bar_s if e.max_shield > 0.0 else 0.0, 1.0 if boss else 0.0, 0.0)
			_bars.put(e.uid, Transform3D(Basis.IDENTITY, n.pos + Vector3(0, n.h + 0.8, 0)), fill)
		else:
			_bars.drop(e.uid)
	_sync_dying(delta)
	for b in _batches.values():
		b.flush()
	_bars.flush()


## Topple backwards (flyers drop to the ground first), lie still, sink away.
const HIT_FLASH := 0.14  # seconds a blow's flash takes to fade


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
		# Each one falls its own way (`side`), thrown back a little by the blow.
		var thrown := 1.0 - pow(1.0 - clampf(t / 0.4, 0.0, 1.0), 2.0)
		var dir := float(d.yaw) + PI + float(d.side)
		var push := thrown * 0.35 * float(d.h)
		var axis := Vector3.RIGHT.rotated(Vector3.UP, float(d.side))
		var basis := Basis(Vector3.UP, d.yaw) * Basis(axis, tilt)
		var xf := Transform3D(basis.scaled(Vector3.ONE * UNIT_SCALE), Vector3(d.pos.x + sin(dir) * push, y, d.pos.z + cos(dir) * push))
		_batch(d.type).put(d.key, xf, Color(d.phase, -1.0, 0.0, clampf(1.0 - (t - fall) / HIT_FLASH, 0.0, 1.0)))


func _batch(type_id: String) -> UnitBatch:
	if not _batches.has(type_id):
		var b := UnitBatch.new(type_id)
		add_child(b)
		_batches[type_id] = b
	return _batches[type_id]


func _sync_projectiles() -> void:
	var live := {}
	var lists := {}
	var now := Time.get_ticks_msec() * 0.001
	for p in sim.projectiles:
		live[p.uid] = true
		var rec: Dictionary = _projectiles.get(p.uid, {})
		if rec.is_empty():
			continue
		var target: SimEnemy = sim.enemy_by_uid(p.target_uid)
		if target != null:
			rec.end_y = enemy_world_pos(target).y + UnitModels.height(target.type_id) * 0.55
		var at: Vector2 = (rec.prev as Vector2).lerp(p.pos, _alpha)
		var remaining := at.distance_to(p.target_pos)
		var f := clampf(1.0 - remaining / maxf(rec.total, 0.01), 0.0, 1.0)
		var pos := Vector3(at.x, lerpf(rec.start.y, rec.end_y, f) + sin(f * PI) * rec.arc, at.y)
		var step: Vector3 = pos - rec.pos
		# Keep the last heading when the step is (almost) vertical, e.g. at the top of a lob.
		if step.length_squared() > 0.0001 and absf(step.normalized().y) < 0.995:
			rec.basis = Basis.looking_at(step, Vector3.UP)
		rec.pos = pos
		if not lists.has(rec.kind):
			lists[rec.kind] = []
		lists[rec.kind].append(Transform3D(rec.basis, pos))
		if rec.kind == "fireball" and now - float(rec.trail) > 0.025:
			rec.trail = now
			_fx_batch("fire").emit(pos, Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.6), randf_range(-0.4, 0.4)), 0.35, randf_range(0.25, 0.45), FIRE_TRAIL)
	for uid in _projectiles.keys():
		if not live.has(uid):
			_projectiles.erase(uid)
	for kind in _proj_batches:
		var base := String(kind).get_slice(":", 0)
		_fill(_proj_batches[kind], lists.get(base, []))
	for kind in lists:
		if not _proj_batches.has(kind):
			_proj_batch(kind)
			_fill(_proj_batches[kind], lists[kind])
			if _proj_batches.has(kind + ":streak"):
				_fill(_proj_batches[kind + ":streak"], lists[kind])


func _fill(mmi: MultiMeshInstance3D, xforms: Array) -> void:
	var mm := mmi.multimesh
	if xforms.size() > mm.instance_count:
		mm.instance_count = maxi(16, xforms.size() * 2)
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	mm.visible_instance_count = xforms.size()
	mmi.visible = not xforms.is_empty()


# ------------------------------------------------------------------ events

func _on_event(ev: Dictionary) -> void:
	match ev.t:
		"spawn": _spawn_enemy(sim.enemy_by_uid(ev.uid))
		"death":
			_remove_enemy(ev.uid, true)
			float_text(ground(ev.pos, 2.4), "+%d" % ev.reward, Color(1.0, 0.85, 0.3))
			var def: Dictionary = sim.enemy_defs[ev.type]
			if def.get("death_fx", "") == "lava":
				_lava_death(ground(ev.pos), ev.type)
			elif def.get("death_fx", "") == "ice":
				_ice_death(ground(ev.pos), ev.type)
		"split":
			var src := sim.enemy_by_uid(ev.uid)
			if src:
				var c := enemy_world_pos(src)
				var h := UnitModels.height(src.type_id) * UNIT_SCALE
				fire_burst(c + Vector3(0, h * 0.5, 0), 1.6)
				debris(c + Vector3(0, h * 0.6, 0), Color(0.12, 0.1, 0.09), 22, 9.0, 0.45)
				smoke(c + Vector3(0, h * 0.4, 0), Color(0.2, 0.17, 0.15), 10, 3.0, 2.5)
				ring(c + Vector3(0, 0.3, 0), ev.radius, Color(1.0, 0.45, 0.1), 0.8)
				_flash(c + Vector3(0, h * 0.6, 0), Color(1.0, 0.5, 0.15), 22.0)
		"leak":
			_remove_enemy(ev.uid, false)
			var r: SimRoute = field.ground_routes[0]
			var gate := ground(r.position_at(r.length), 2.0)
			if ev.lost > 0:
				ring(gate, 6.0, Color(1.0, 0.2, 0.15), 0.6)
				float_text(gate + Vector3(0, 3, 0), "-%d" % ev.lost, Color(1.0, 0.3, 0.25), 1.6)
			else:
				ring(gate, 7.0, Color(0.5, 0.85, 1.0), 0.5)
		"maze_changed":
			refresh_paths()
		"tower_built", "tower_upgraded":
			_rebuild_tower(ev.slot)
			var at := slot_world_pos(ev.slot)
			puff(at + Vector3(0, 1.0, 0), Color(0.75, 0.7, 0.62), 18, 4.0, 0.45)
			if ev.t == "tower_upgraded":
				# A golden burst up the new walls: the upgrade reads even zoomed out.
				ring(at + Vector3(0, 0.3, 0), 4.5, Color(1.0, 0.82, 0.35), 0.7)
				puff(at + Vector3(0, 3.5, 0), Color(1.0, 0.85, 0.4), 26, 5.5, 0.3)
				_flash(at + Vector3(0, 5, 0), Color(1.0, 0.8, 0.4), 14.0)
				float_text(at + Vector3(0, 8.5, 0), "▲", Color(1.0, 0.85, 0.4), 1.4)
		"tower_sold":
			_thaw(ev.slot, false)
			if _towers.has(ev.slot):
				_sink_tower(_towers[ev.slot])
				_towers.erase(ev.slot)
				_aim.erase(ev.slot)
				_merge_tower_bodies()
			puff(slot_world_pos(ev.slot) + Vector3(0, 1.0, 0), Color(0.75, 0.7, 0.62), 14, 3.0, 0.4)
		"shot": _on_shot(ev)
		"hit": _on_hit(ev)
		"heal", "rally":
			var src := sim.enemy_by_uid(ev.uid)
			if src:
				ring(enemy_world_pos(src) + Vector3(0, 0.4, 0), ev.radius, Color(0.4, 1.0, 0.45) if ev.t == "heal" else Color(1.0, 0.3, 0.2), 0.7)
		"breath": _breath_fx(ev)
		"thaw": _thaw(ev.slot, true)
		"land", "take_off":
			var src := sim.enemy_by_uid(ev.uid)
			if src:
				if _enemies.has(ev.uid):
					_enemies[ev.uid].dive = 1.4  # glides down onto (or back up from) its landing spot
				var g := ground(src.pos, 0.3)
				ring(g, 10.0 if ev.t == "land" else 7.0, Color(0.85, 0.95, 1.0), 1.0)
				puff(g + Vector3(0, 0.6, 0), Color(0.93, 0.96, 1.0), 40 if ev.t == "land" else 24, 11.0, 0.4)
				smoke(g + Vector3(0, 0.8, 0), Color(0.88, 0.92, 0.96), 12, 2.6, 2.2)
				if ev.t == "land":
					debris(g + Vector3(0, 0.6, 0), Color(0.8, 0.86, 0.92), 24, 9.0, 0.4)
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


## A lava creature dies: the crust bursts, fire and basalt chunks fly, smoke
## hangs over the spot. The boss gets a column of fire and a ring of heat.
func _lava_death(at: Vector3, type_id: String) -> void:
	var big: bool = sim.enemy_defs[type_id].get("boss", false)
	var h := UnitModels.height(type_id) * UNIT_SCALE
	if not big:
		fire_burst(at + Vector3(0, 0.3, 0), 0.5)
		debris(at + Vector3(0, 0.6, 0), Color(0.12, 0.1, 0.09), 6, 5.0, 0.25)
		return
	for i in 3:
		fire_burst(at + Vector3(0, h * (0.2 + 0.25 * i), 0), 2.2 - i * 0.4)
	debris(at + Vector3(0, h * 0.5, 0), Color(0.12, 0.1, 0.09), 48, 12.0, 0.7)
	debris(at + Vector3(0, h * 0.5, 0), Color(1.0, 0.45, 0.1), 16, 9.0, 0.35)
	smoke(at + Vector3(0, 1.5, 0), Color(0.16, 0.14, 0.13), 26, 5.0, 4.5)
	ring(at + Vector3(0, 0.3, 0), 9.0, Color(1.0, 0.45, 0.1), 1.0)
	ring(at + Vector3(0, 0.3, 0), 14.0, Color(1.0, 0.75, 0.4), 1.4)
	_flash(at + Vector3(0, h * 0.6, 0), Color(1.0, 0.55, 0.2), 40.0)


## A flight boss dies: it shatters in the air, ice and snow rain down and a cold
## flash rolls over the field (the body falls and topples as every unit does).
func _ice_death(at: Vector3, type_id: String) -> void:
	var h := UnitModels.height(type_id) * UNIT_SCALE
	var air := at + Vector3(0, FLY_ALTITUDE + DRAGON_LIFT * 0.5, 0)
	shards(air, Color(0.75, 0.92, 1.0), 60, 16.0, 1.4)
	shards(air, Color(0.95, 0.98, 1.0), 30, 10.0, 0.9)
	debris(air, Color(0.62, 0.78, 0.9), 30, 12.0, 0.55)
	puff(air, Color(0.92, 0.96, 1.0), 50, 12.0, 1.4)
	smoke(at + Vector3(0, 1.5, 0), Color(0.86, 0.91, 0.96), 26, 5.5, 4.5)
	ring(at + Vector3(0, 0.3, 0), 10.0, Color(0.6, 0.85, 1.0), 1.0)
	ring(at + Vector3(0, 0.3, 0), 16.0, Color(0.85, 0.95, 1.0), 1.5)
	_flash(air + Vector3(0, h * 0.3, 0), Color(0.6, 0.85, 1.0), 44.0)


## The frost breath: a stream of icy mist from the dragon's jaws to the tower,
## then a crust of ice that stays on the tower until it thaws.
func _breath_fx(ev: Dictionary) -> void:
	var src := sim.enemy_by_uid(ev.uid)
	if src == null or not _towers.has(ev.slot):
		return
	var n: Dictionary = _enemies.get(ev.uid, {})
	var body: Vector3 = n.pos if not n.is_empty() else enemy_world_pos(src)
	var yaw := float(n.get("yaw", 0.0))
	var from := body + Vector3(sin(yaw) * 2.8, UnitModels.height(src.type_id) * UNIT_SCALE * 0.62, cos(yaw) * 2.8)  # the jaws (generated model, wings raised)
	var to := slot_world_pos(ev.slot) + Vector3(0, 2.5, 0)
	var mist := [[0.0, Color(0.85, 0.95, 1.0, 0.0)], [0.12, Color(0.8, 0.93, 1.0, 0.75)], [1.0, Color(0.9, 0.96, 1.0, 0.0)]]
	var b := _fx_batch("smoke")
	for i in _amount(48):
		var f := randf()
		var p := from.lerp(to, f) + _in_sphere(0.3 + f * 0.8)
		var v := (to - from).normalized() * randf_range(5.0, 9.0) + _in_sphere(0.8)
		b.emit(p, v, randf_range(0.5, 0.8), randf_range(0.5, 0.9) * (0.5 + f), mist, 0.5, 1.5)
	shards(to, Color(0.8, 0.95, 1.0), 18, 7.0, 0.7)
	ring(slot_world_pos(ev.slot) + Vector3(0, 0.3, 0), 4.0, Color(0.7, 0.9, 1.0), 0.7)
	_ice_over(ev.slot)


func _ice_over(slot: int) -> void:
	if _iced.has(slot):
		return
	var ice := MeshInstance3D.new()
	ice.name = "Ice_%d" % slot
	ice.mesh = _ice_mesh()
	ice.position = slot_world_pos(slot) + Vector3(0, 0.2, 0)
	ice.rotation.y = randf() * TAU
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ice)
	ice.scale = Vector3(1, 0.05, 1)
	ice.create_tween().tween_property(ice, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_iced[slot] = ice


func _thaw(slot: int, burst: bool) -> void:
	if not _iced.has(slot):
		return
	var ice: Node3D = _iced[slot]
	_iced.erase(slot)
	if burst:
		shards(ice.position + Vector3(0, 2.0, 0), Color(0.8, 0.95, 1.0), 22, 8.0, 0.8)
		puff(ice.position + Vector3(0, 1.5, 0), Color(0.9, 0.96, 1.0), 12, 4.0, 0.5)
	ice.queue_free()


static var _ice_cache: Mesh

## A cage of ice crystals around a tower: translucent, pale blue, a little glow.
static func _ice_mesh() -> Mesh:
	if _ice_cache:
		return _ice_cache
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.9, 1.0, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.12
	mat.metallic_specular = 0.9
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.55, 0.75)
	mat.emission_energy_multiplier = 0.35
	mat.rim_enabled = true
	mat.rim = 0.6
	var a := MeshKit.Assembly.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in 11:
		var ang := TAU * i / 11.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(1.0, 1.7)
		var h := rng.randf_range(1.6, 4.2)
		a.add(MeshKit.cyl(rng.randf_range(0.3, 0.5), 0.02, h, 5),
			MeshKit.at(Vector3(cos(ang) * r, h * 0.42, sin(ang) * r), Vector3(sin(ang) * -18.0, 0, cos(ang) * 18.0)), mat)
	a.add(MeshKit.cyl(1.9, 1.5, 0.5, 9), MeshKit.at(Vector3(0, 0.25, 0)), mat)
	_ice_cache = a.bake()
	return _ice_cache


## Snow kicked up under a landed dragon's beating wings.
func _ground_dust(e: SimEnemy, n: Dictionary, delta: float) -> void:
	n.fx = float(n.fx) - delta
	if n.fx > 0.0:
		return
	n.fx = 0.35
	var g := ground(e.pos, 0.4)
	var ramp := [[0.0, Color(0.93, 0.96, 1.0, 0.7)], [1.0, Color(0.93, 0.96, 1.0, 0.0)]]
	for i in 3:
		var a := randf() * TAU
		_fx_batch("puff").emit(g + Vector3(cos(a), 0, sin(a)) * 4.0, Vector3(cos(a), 0.4, sin(a)) * 5.0, 0.8, randf_range(0.3, 0.5), ramp)


func _spawn_enemy(e: SimEnemy) -> void:
	if e == null:
		return
	var h_true := UnitModels.height(e.type_id)
	var start := enemy_world_pos(e)
	if e.emerge_time > 0.0:
		start = _emerge_pos(e, h_true * UNIT_SCALE)
		var src := _emerge_source(e)
		ring(src + Vector3(0, 0.3, 0), 6.0, Color(1.0, 0.45, 0.1), 0.9)
		fire_burst(src, 1.8)
		debris(src + Vector3(0, 0.5, 0), Color(0.12, 0.1, 0.09), 26, 10.0, 0.5)
		smoke(src + Vector3(0, 1.0, 0), Color(0.18, 0.15, 0.14), 14, 3.5, 3.0)
		_flash(src + Vector3(0, 3, 0), Color(1.0, 0.5, 0.15), 30.0)
	var dive := 0.0
	var yaw := 0.0
	if e.def.has("flight"):
		# Arrives in a long dive from high behind its line, with a cry of frost
		# where its shadow first falls.
		dive = 3.0
		var ahead := e.route.direction_at(0.0)
		yaw = atan2(ahead.x, ahead.y)
		start = ground(e.pos - ahead * DIVE_BACK, DIVE_HEIGHT)
		var g := ground(e.pos, 0.3)
		ring(g, 14.0, Color(0.6, 0.85, 1.0), 1.4)
		ring(g, 8.0, Color(0.85, 0.95, 1.0), 1.0)
		puff(g + Vector3(0, 0.5, 0), Color(0.92, 0.96, 1.0), 36, 11.0, 0.4)
		smoke(g + Vector3(0, 0.8, 0), Color(0.85, 0.9, 0.95), 12, 2.6, 2.5)
	_enemies[e.uid] = {"type": e.type_id, "pos": start, "yaw": yaw, "h": h_true * UNIT_SCALE, "h_true": h_true,
		"phase": randf(), "walk": 0.0, "flash": 0.0, "hp": e.health + e.shield, "fx": 0.0, "dive": dive,
		"prev": enemy_world_pos(e), "grow": 0.0 if e.emerge_time <= 0.0 and dive <= 0.0 else 1.0,
		"flinch": 0.0, "bar": e.health / e.max_health, "bar_s": 1.0}


## Where an emerging enemy climbs out: back along its road and off to the side,
## in the lava beside the bridge it spawns behind (Ashen 3), sunk below the surface.
func _emerge_source(e: SimEnemy) -> Vector3:
	var d := maxf(0.0, e.dist - 5.0)
	var dir := e.route.direction_at(d)
	var p := e.route.position_at(d) + Vector2(-dir.y, dir.x) * 4.0
	return ground(p)


func _emerge_pos(e: SimEnemy, h: float) -> Vector3:
	var f := clampf(1.0 - e.emerge_time / maxf(float(e.def.get("emerge", 1.0)), 0.01), 0.0, 1.0)
	var src := _emerge_source(e) - Vector3(0, h * 0.85, 0)
	var dst := enemy_world_pos(e)
	var up := 1.0 - (1.0 - f) * (1.0 - f)  # rises fast, then hauls itself onto the bank
	return Vector3(lerpf(src.x, dst.x, f * f), lerpf(src.y, dst.y, up), lerpf(src.z, dst.z, f * f))


## Lava pours off it while it climbs.
func _emerge_fx(e: SimEnemy, n: Dictionary, delta: float) -> void:
	n.fx = float(n.fx) - delta
	if n.fx > 0.0:
		return
	n.fx = 0.18
	var src := _emerge_source(e)
	_fx_batch("fire").emit(src + _in_sphere(1.5) + Vector3(0, 0.3, 0), Vector3(0, randf_range(2.0, 4.0), 0), 0.7, randf_range(1.6, 2.6), FIRE_RAMP, 0.6, 1.0)
	smoke(src + Vector3(0, 1.0, 0), Color(0.2, 0.17, 0.15), 2, 3.0, 2.2)


## Heat after a split: shimmering rings at the aura's edge and sparks rising.
func _aura_fx(e: SimEnemy, n: Dictionary, delta: float) -> void:
	n.fx = float(n.fx) - delta
	if n.fx > 0.0:
		return
	n.fx = 0.5
	var r := float(e.def.split.aura.radius)
	ring(n.pos + Vector3(0, 0.3, 0), r, Color(1.0, 0.4, 0.08), 0.6, false)
	for i in 4:
		var a := randf() * TAU
		_fx_batch("fire").emit(n.pos + Vector3(cos(a), 0.2, sin(a)) * r * randf_range(0.3, 0.95), Vector3(0, randf_range(1.5, 3.0), 0), 0.6, randf_range(0.5, 0.9), FIRE_TRAIL, 0.6, 1.0)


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
			"side": randf_range(-0.8, 0.8), "from_y": n.pos.y, "ground_y": field.walk_height(n.pos.x, n.pos.z), "t": 0.0, "puffed": false})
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
	var head := node.get_node_or_null("Head") as Node3D
	if head:  # an upgraded tower keeps facing where it did
		var yaw: float = _aim[slot].yaw if _aim.has(slot) else 0.0
		_aim[slot] = {"yaw": yaw, "want": yaw, "kick": 0.0, "rest": head.position}
		_pose_head(slot)
	else:
		_aim.erase(slot)
	node.set_meta("popping", true)
	_merge_tower_bodies()  # drops the old body of this slot, if any
	node.scale = Vector3(1, 0.3, 1)
	var tw := node.create_tween()  # dies with the node if it is rebuilt again mid-pop
	tw.tween_property(node, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		node.set_meta("popping", false)
		_merge_tower_bodies())


## A sold tower folds into its own dust instead of blinking out. While its body
## is still in the merged mesh (the new merge lands a few frames later, longer on
## a phone) the fold would play hidden inside that full-size copy, so it waits
## for the merge without it.
var _sinking: Array[Node3D] = []

func _sink_tower(node: Node3D) -> void:
	node.name = "Sold"
	var body := node.get_node_or_null("Body") as Node3D
	if body != null and not body.visible:
		_sinking.append(node)
		return
	_fold(node)


func _fold(node: Node3D) -> void:
	for c in node.get_children():
		(c as Node3D).visible = true
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector3(0.85, 0.02, 0.85), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(node.queue_free)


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
	_batch_heads()
	var gen := _merge_generation
	_merge_tasks.append(WorkerThreadPool.add_task(func():
		var t0 := Time.get_ticks_usec()
		var merge := MeshKit.Merge.new()
		for part in parts:
			merge.add(part[0], part[1])
		var mesh := merge.bake()
		_finish_tower_merge.call_deferred(gen, mesh, bodies, (Time.get_ticks_usec() - t0) / 1000.0)))


func _batch_heads() -> void:
	var groups := {}
	for slot in _towers:
		var node: Node3D = _towers[slot]
		var head := node.get_node_or_null("Head") as MeshInstance3D
		if head == null or node.get_meta("popping", false) or node.is_queued_for_deletion():
			continue
		var t: SimTower = sim.towers[slot]
		var look := "%s|%d|%s" % [t.type_id, t.level, t.branch]
		if not groups.has(look):
			groups[look] = []
		groups[look].append(slot)
	for look in _head_batches.keys():
		if not groups.has(look):
			_head_batches[look].queue_free()
			_head_batches.erase(look)
	_head_of.clear()
	for look in groups:
		var slots: Array = groups[look]
		var first := _towers[slots[0]].get_node("Head") as MeshInstance3D
		if not _head_batches.has(look):
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Heads_" + look.replace("|", "_")
			mmi.multimesh = MultiMesh.new()
			mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			mmi.multimesh.mesh = first.mesh
			add_child(mmi)
			_head_batches[look] = mmi
		var mm: MultiMesh = _head_batches[look].multimesh
		mm.instance_count = slots.size()
		for i in slots.size():
			_head_of[slots[i]] = [look, i]
			var head := _towers[slots[i]].get_node("Head") as MeshInstance3D
			head.visible = false
			mm.set_instance_transform(i, _head_xform(slots[i]))


func _head_xform(slot: int) -> Transform3D:
	var node: Node3D = _towers[slot]
	return node.transform * (node.get_node("Head") as Node3D).transform


func _finish_tower_merge(gen: int, mesh: ArrayMesh, bodies: Array[MeshInstance3D], ms: float) -> void:
	_collect_merge_tasks()
	if gen != _merge_generation or not is_inside_tree():
		return  # a newer merge is on its way
	_tower_bodies.mesh = mesh
	for body in bodies:
		if is_instance_valid(body):
			body.visible = false
	for node in _sinking:
		if is_instance_valid(node):
			_fold(node)
	_sinking.clear()
	last_merge_ms = ms


## Waits on the merge tasks that are done (all of them when `all`).
func _collect_merge_tasks(all := false) -> void:
	for id in _merge_tasks.duplicate():
		if all or WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_merge_tasks.erase(id)


func _exit_tree() -> void:
	_collect_merge_tasks(true)


func _muzzle(slot: int) -> Vector3:
	var t: SimTower = sim.towers.get(slot)
	if t == null:
		return slot_world_pos(slot) + Vector3(0, 4, 0)
	return slot_world_pos(slot) + Vector3(0, TowerModels.muzzle_height(t.type_id, t.level, t.branch), 0)


func _on_shot(ev: Dictionary) -> void:
	var from := _muzzle(ev.slot)
	var target: SimEnemy = sim.enemy_by_uid(ev.target)
	var to := enemy_world_pos(target) + Vector3(0, UnitModels.height(target.type_id) * 0.55, 0) if target else from
	if _aim.has(ev.slot):
		_aim[ev.slot].want = atan2(to.x - from.x, to.z - from.z)
		_aim[ev.slot].kick = 1.0
	if not ev.has("proj"):  # hitscan beam
		_beam(from, to, Color(0.8, 0.5, 1.0))
		return
	var arc := 0.0
	if ev.kind in ["shell", "vial", "fireball"]:
		arc = 3.5
	elif ev.kind == "mortar":
		arc = 11.0  # lobbed high over walls and trees
	elif ev.kind == "frost":
		arc = 1.2
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	_projectiles[ev.proj] = {"start": from, "end_y": to.y, "kind": ev.kind, "arc": arc, "pos": from, "trail": 0.0, "prev": Vector2(from.x, from.z),
		"basis": Basis.looking_at(flat, Vector3.UP) if flat.length_squared() > 0.0001 else Basis.IDENTITY,
		"total": Vector2(from.x, from.z).distance_to(Vector2(to.x, to.z))}
	if ev.kind in ["shell", "mortar"]:
		puff(from, Color(1.0, 0.72, 0.3), 5, 4.5, 0.35)
		puff(from, Color(0.8, 0.78, 0.74), 12 if ev.kind == "mortar" else 8, 3.5, 0.55 if ev.kind == "mortar" else 0.4)
	elif ev.kind == "fireball":
		puff(from, Color(1.0, 0.55, 0.2), 8, 3.0, 0.4)
	elif ev.kind == "frost":
		puff(from, Color(0.8, 0.95, 1.0), 4, 2.0, 0.25)
	elif ev.kind == "vial":
		puff(from, Color(0.5, 0.95, 0.3), 4, 2.0, 0.25)


## Turning heads (ballista, cannon): slot -> {yaw, want, kick, rest}. A head
## follows its target between shots, swings to a new one instead of snapping,
## and recoils along its barrel when it fires.
var _aim := {}
const HEAD_TURN := 14.0   # 1/s, exponential
const HEAD_RECOIL := 0.45  # metres at the shot


func _sync_towers(delta: float) -> void:
	for slot in _aim:
		var a: Dictionary = _aim[slot]
		var t: SimTower = sim.towers.get(slot)
		if t == null or not _towers.has(slot):
			continue
		var n: Dictionary = _enemies.get(t.target_uid, {})
		if not n.is_empty() and t.freeze_time <= 0.0:
			var to := Vector2(n.pos.x - t.pos.x, n.pos.z - t.pos.y)
			if to.length() < float(t.stats().range) * 1.1 and to.length() > 0.1:
				a.want = atan2(to.x, to.y)
		var turn := angle_difference(a.yaw, a.want)
		if absf(turn) < 0.002 and a.kick <= 0.0:
			continue
		a.yaw = wrapf(a.yaw + turn * (1.0 - exp(-HEAD_TURN * delta)), -PI, PI)
		a.kick = maxf(0.0, float(a.kick) - delta * 4.0)
		_pose_head(slot)


func _pose_head(slot: int) -> void:
	var a: Dictionary = _aim[slot]
	var node: Node3D = _towers[slot]
	var head := node.get_node_or_null("Head") as Node3D
	if head == null:
		return
	head.rotation.y = float(a.yaw) - node.rotation.y
	var back: float = HEAD_RECOIL * float(a.kick) * float(a.kick)
	head.position = (a.rest as Vector3) - Vector3(sin(head.rotation.y), 0, cos(head.rotation.y)) * back
	if _head_of.has(slot):
		var at: Array = _head_of[slot]
		(_head_batches[at[0]] as MultiMeshInstance3D).multimesh.set_instance_transform(at[1], _head_xform(slot))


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
			puff(c, Color(0.62, 0.86, 1.0, 0.45), 7, 3.5, 0.55)  # thin: a thick white cloud hid the target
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


# ------------------------------------------------------------------ projectile looks

## One MultiMesh per projectile look (plus one for its speed streaks), filled
## every frame from the live projectiles: a draw call per kind in flight, not per shot.
func _proj_batch(kind: String) -> void:
	var mesh: Mesh
	var mat: Material
	var streak := []
	match kind:
		"arrow":
			mesh = MeshKit.box(Vector3(0.07, 0.07, 1.1))
			mat = MeshKit.plain(Color(0.85, 0.8, 0.65), 0.8)
			streak = [0.4, 3.2, 0.09]
		"snipe":
			mesh = MeshKit.box(Vector3(0.09, 0.09, 1.6))
			mat = MeshKit.plain(Color(0.9, 0.85, 0.7), 0.8)
			streak = [0.6, 6.5, 0.12]
		"bolt":
			mesh = MeshKit.box(Vector3(0.14, 0.14, 2.4))
			mat = MeshKit.plain(Color(0.4, 0.3, 0.2), 0.7)
			streak = [1.0, 4.5, 0.16]
		"shell":
			mesh = MeshKit.sphere(0.34, 8)
			mat = MeshKit.plain(Color(0.1, 0.1, 0.11), 0.4, 0.8)
		"mortar":
			mesh = MeshKit.sphere(0.5, 10)
			mat = MeshKit.plain(Color(0.1, 0.1, 0.11), 0.4, 0.8)
		"fireball":
			mesh = MeshKit.sphere(0.38, 8)
			mat = MeshKit.plain(Color(1.0, 0.36, 0.06), 0.5, 0.0, 1.4)
		"frost":
			mesh = MeshKit.sphere(0.32, 8)
			mat = MeshKit.plain(Color(0.6, 0.88, 1.0), 0.2, 0.0, 2.0)
		_:
			mesh = MeshKit.sphere(0.28, 8)
			mat = MeshKit.plain(Color(0.45, 0.9, 0.25), 0.3, 0.0, 1.5)
	_proj_batches[kind] = _instances(kind, mesh, mat)
	if not streak.is_empty():
		_proj_batches[kind + ":streak"] = _instances(kind + "_streak", _streak(streak[0], streak[1], streak[2]), _fx_material("streak"))


func _instances(node_name: String, mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 16
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Shots_" + node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-300, -50, -300), Vector3(600, 200, 600))
	add_child(mmi)
	return mmi


# ------------------------------------------------------------------ effects
# Every particle effect goes through a few shared FxBatch MultiMeshes (one per
# look), so the draw-call count does not grow with the number of hits.

const FIRE_RAMP := [[0.0, Color(0.95, 0.45, 0.1, 0.8)], [0.4, Color(0.8, 0.22, 0.04, 0.6)], [1.0, Color(0.15, 0.08, 0.05, 0.0)]]
const FIRE_TRAIL := [[0.0, Color(1.0, 0.5, 0.12, 0.8)], [1.0, Color(0.3, 0.12, 0.05, 0.0)]]


func _fx_batch(look: String) -> FxBatch:
	if _fx.has(look):
		return _fx[look]
	var b: FxBatch
	match look:
		"puff":
			b = FxBatch.new(MeshKit.sphere(0.5, 4), _fx_material("puff"), FxBatch.Orient.TUMBLE, 384)
			b.gravity = Vector3(0, -6.0, 0)
			b.damping = 3.0
		"debris":
			b = FxBatch.new(MeshKit.box(Vector3.ONE), _fx_material("debris"), FxBatch.Orient.TUMBLE)
			b.gravity = Vector3(0, -24.0, 0)
		"smoke":
			b = FxBatch.new(_quad(), _fx_material("smoke"), FxBatch.Orient.BILLBOARD)
			b.gravity = Vector3(0, 0.9, 0)
			b.damping = 0.75
		"shard":
			b = FxBatch.new(MeshKit.box(Vector3(0.12, 0.6, 0.12)), _fx_material("shard"), FxBatch.Orient.ALONG_VELOCITY)
			b.gravity = Vector3(0, -14.0, 0)
		"fire":
			b = FxBatch.new(_quad(), _fx_material("fire"), FxBatch.Orient.BILLBOARD)
			b.gravity = Vector3(0, 3.0, 0)
		_:  # "ring": flat annulus on the ground, growing and fading
			b = FxBatch.new(_ring_mesh, _fx_material("ring"), FxBatch.Orient.FLAT, 64)
			b.ease_out = true
	b.set_cap(maxi(16, roundi(b.cap * float(_budget.particles))))
	b.name = "Fx_" + look
	add_child(b)
	_fx[look] = b
	return b


## A random direction within `spread` degrees of straight up.
static func _cone(spread_deg: float) -> Vector3:
	var a := deg_to_rad(spread_deg) * sqrt(randf())
	var phi := randf() * TAU
	return Vector3(sin(a) * cos(phi), cos(a), sin(a) * sin(phi))


static func _in_sphere(r: float) -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0) * r


func ring(center: Vector3, radius: float, color: Color, time: float, expand := true) -> void:
	# alpha eases in (stays strong, then fades), as the old tween did
	_fx_batch("ring").emit(center, Vector3.ZERO, time, radius, [[0.0, Color(color, 0.85)], [0.5, Color(color, 0.74)], [0.8, Color(color, 0.42)], [1.0, Color(color, 0.0)]], 0.15 if expand else 1.0, 1.0)


func puff(center: Vector3, color: Color, amount: int, speed: float, size: float) -> void:
	var ramp := [[0.0, Color(color, color.a * 0.9)], [1.0, Color(color, 0.0)]]
	var b := _fx_batch("puff")
	for i in _amount(amount):
		b.emit(center, _cone(75.0) * randf_range(0.4, 1.0) * speed, 0.6, size * randf_range(0.6, 1.2), ramp)


## A fading speed streak behind a projectile (+Z is behind after look_at).
func _streak(from_z: float, length: float, width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in [Vector3.RIGHT, Vector3.UP]:  # two crossed ribbons: visible from any side
		var a: Vector3 = axis * width
		for v in [[-a, from_z, 0.6], [a, from_z, 0.6], [Vector3.ZERO, from_z + length, 0.0]]:
			st.set_color(Color(1.0, 0.95, 0.8, v[2]))
			st.add_vertex(v[0] + Vector3(0, 0, v[1]))
	return st.commit()


## Shared particle materials; the particle colour comes in as vertex colour.
var _fx_mats: Dictionary = {}

func _fx_material(kind: String) -> Material:
	if _fx_mats.has(kind):
		return _fx_mats[kind]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	# FxBatch colours arrive per instance as sRGB values (CPUParticles converted them for us)
	m.vertex_color_is_srgb = kind not in ["streak", "fire_particles"]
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
		"smoke", "fire", "fire_particles":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_texture = load("res://assets/textures/smoke_puff.png")
			# FxBatch quads face the camera as billboards; the meteor's own particles spin too
			m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if kind == "fire_particles" else BaseMaterial3D.BILLBOARD_ENABLED
			m.billboard_keep_scale = true
			if kind != "smoke":
				m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		"puff":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"ring":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.no_depth_test = true
			m.disable_fog = true
	_fx_mats[kind] = m
	return m


static func _curve(points: Array) -> Curve:
	var c := Curve.new()
	for pt in points:
		c.add_point(Vector2(pt[0], pt[1]))
	return c


## Chunks of earth and stone thrown out and falling back (lit, tumbling).
func debris(center: Vector3, color: Color, amount: int, speed: float, size: float) -> void:
	var b := _fx_batch("debris")
	for i in _amount(amount):
		b.emit(center, _cone(50.0) * randf_range(0.5, 1.0) * speed, 0.9, size * randf_range(0.5, 1.3), [[0.0, color]], 1.0, 1.0, randf_range(-7.0, 7.0), 0.8)


## Slow, rising, spreading smoke that lingers after the blast.
func smoke(center: Vector3, color: Color, amount: int, size: float, lifetime: float) -> void:
	var ramp := [[0.0, Color(color, 0.0)], [0.15, Color(color, 0.7)], [1.0, Color(color, 0.0)]]
	var b := _fx_batch("smoke")
	for i in _amount(amount):
		b.emit(center + _in_sphere(0.6), _cone(40.0) * randf_range(0.6, 1.6), lifetime * randf_range(0.85, 1.0), size * randf_range(0.7, 1.1), ramp, 0.5, 1.0)


## Bright splinters flying outward (ice, venom droplets), stretched along their flight.
func shards(center: Vector3, color: Color, amount: int, speed: float, size: float) -> void:
	var b := _fx_batch("shard")
	for i in _amount(amount):
		b.emit(center, _cone(80.0) * randf_range(0.5, 1.0) * speed, 0.55, size * randf_range(0.6, 1.2), [[0.0, color]], 1.0, 0.9, 0.0, 0.6)


## A burst of flame quads (fire bomb hits): additive, rising, short.
func fire_burst(center: Vector3, size: float) -> void:
	var b := _fx_batch("fire")
	for i in _amount(22):
		b.emit(center + Vector3(0, 0.5, 0) + _in_sphere(1.2 * size), _cone(30.0) * randf_range(1.5, 4.0), 0.8 * randf_range(0.8, 1.0),
			size * randf_range(1.4, 2.4), FIRE_RAMP, 0.6, 1.0)


## Fire and smoke streaming off the falling meteor (a world-space trail).
func _meteor_tail() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _quad()
	p.material_override = _fx_material("fire_particles")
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
	var l: Label3D = _take(_texts, _next_text)
	_next_text = (_next_text + 1) % _texts.size()
	if l == null:
		return
	l.text = text
	l.modulate = color
	l.pixel_size = 0.0004 * size
	l.position = at
	l.visible = true
	var tw := _restart_tween(l).set_parallel()
	tw.tween_property(l, "position", at + Vector3(0, 2.5, 0), 0.8).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "pixel_size", 0.0011 * size, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.3)
	tw.chain().tween_callback(l.hide)


func _beam(from: Vector3, to: Vector3, _color: Color) -> void:
	var d := to - from
	if d.length_squared() < 0.01 or absf(d.normalized().y) > 0.995:
		return
	var mi: MeshInstance3D = _take(_beams, _next_beam)
	_next_beam = (_next_beam + 1) % _beams.size()
	if mi == null:
		return
	mi.scale = Vector3.ONE
	mi.look_at_from_position((from + to) * 0.5, to, Vector3.UP)
	mi.scale = Vector3(1, 1, from.distance_to(to))
	mi.visible = true
	var tw := _restart_tween(mi)
	tw.tween_property(mi, "scale:x", 0.05, 0.16)
	tw.parallel().tween_property(mi, "scale:y", 0.05, 0.16)
	tw.tween_callback(mi.hide)


func _flash(at: Vector3, color: Color, light_range: float) -> void:
	var light: OmniLight3D = _take(_lights, _next_light)
	_next_light = (_next_light + 1) % _lights.size()
	if light == null:
		return
	light.light_color = color
	light.light_energy = 6.0
	light.omni_range = light_range
	light.position = at
	light.visible = true
	var tw := _restart_tween(light)
	tw.tween_property(light, "light_energy", 0.0, 0.45)
	tw.tween_callback(light.hide)


## The next node of a ring pool: a free one if there is one, else the oldest
## (its effect is cut short). Null for an empty pool.
static func _take(pool: Array, next: int) -> Node3D:
	if pool.is_empty():
		return null
	for i in pool.size():
		var n: Node3D = pool[(next + i) % pool.size()]
		if not n.visible:
			return n
	return pool[next % pool.size()]


func _restart_tween(n: Node) -> Tween:
	var old: Tween = n.get_meta("tw") if n.has_meta("tw") else null
	if old and old.is_valid():
		old.kill()
	var tw := n.create_tween()
	n.set_meta("tw", tw)
	return tw


func _build_fx_pools() -> void:
	_budget = FX_BUDGET.get(WorldBuilder.quality, FX_BUDGET.medium)
	var beam_mesh := MeshKit.box(Vector3(0.16, 0.16, 1.0))
	var beam_mat := MeshKit.plain(Color(0.8, 0.5, 1.0), 0.2, 0.0, 3.0)
	for i in int(_budget.beams):
		var mi := MeshInstance3D.new()
		mi.name = "Beam_%d" % i
		mi.mesh = beam_mesh
		mi.material_override = beam_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_beams.append(mi)
	for i in int(_budget.lights):
		var light := OmniLight3D.new()
		light.name = "Flash_%d" % i
		light.light_energy = 0.0
		light.visible = false
		add_child(light)
		_lights.append(light)
	for i in int(_budget.texts):
		var l := Label3D.new()
		l.name = "Text_%d" % i
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.font_size = 40
		l.outline_size = 10
		l.outline_modulate = Color(0, 0, 0, 0.8)
		l.visible = false
		add_child(l)
		_texts.append(l)


## A burst's particle count on this quality preset (at least one).
func _amount(n: int) -> int:
	return maxi(1, roundi(n * float(_budget.particles)))


# ------------------------------------------------------------------ open field
# The meadow grid (only while building), the enemies' current walk as a thin
# line on the grass, and, for a chosen cell, a ghost tower with its range ring
# (green if it may stand there, red if not) and the walk it would make.

const GRID_COLOR := Color(1.0, 1.0, 0.92, 0.16)
const PATH_COLOR := Color(1.0, 0.93, 0.72, 0.55)
const PREVIEW_COLOR := Color(0.55, 1.0, 0.5, 0.85)
const OK_COLOR := Color(0.5, 1.0, 0.45, 0.9)
const BAD_COLOR := Color(1.0, 0.3, 0.25, 0.95)
var _grid: MeshInstance3D
var _grid_alpha := 0.0
var _path_line: MeshInstance3D
var _preview_line: MeshInstance3D
var _ghost: Node3D
var _ghost_key := ""
## Over the maze preview: the new walk length and how much longer it gets.
var _walk_label: Label3D
var walk_label_text := ""  ## for tests and tools


func _build_field() -> void:
	var m := sim.maze
	var verts := PackedVector3Array()
	var w := 0.09
	var lo := m.origin
	var hi := m.origin + Vector2(m.cols, m.rows) * m.cell
	for c in m.cols + 1:
		var x := lo.x + c * m.cell
		_ribbon(verts, PackedVector2Array([Vector2(x, lo.y), Vector2(x, hi.y)]), w, 0.07, 0.875)
	for r in m.rows + 1:
		var z := lo.y + r * m.cell
		_ribbon(verts, PackedVector2Array([Vector2(lo.x, z), Vector2(hi.x, z)]), w, 0.07, 0.875)
	_grid = MeshInstance3D.new()
	_grid.name = "FieldGrid"
	_grid.mesh = _flat_mesh(verts)
	_grid.material_override = _line_material(GRID_COLOR)
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grid)
	_path_line = _line_node("FieldPath", PATH_COLOR)
	_preview_line = _line_node("FieldPreview", PREVIEW_COLOR)
	_walk_label = Label3D.new()
	_walk_label.name = "WalkLength"
	_walk_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_walk_label.no_depth_test = true
	_walk_label.fixed_size = true
	_walk_label.pixel_size = 0.0011
	_walk_label.font_size = 36
	_walk_label.outline_size = 10
	_walk_label.outline_modulate = Color(0, 0, 0, 0.8)
	_walk_label.render_priority = 6
	_walk_label.visible = false
	add_child(_walk_label)
	refresh_paths()


func _line_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_fog = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 2
	return mat


func _line_node(node_name: String, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.material_override = _line_material(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## A flat strip `width` wide along a polyline, `lift` above the ground, sampled
## every `step` metres so it follows the terrain.
## Narrow strips (`narrow`: the walk lines, a third of a metre) take one height
## per sample for both edges: half the lookups, no visible tilt.
func _ribbon(verts: PackedVector3Array, pts: PackedVector2Array, width: float, lift: float, step := 0.6, narrow := false) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		var side := (b - a).normalized().orthogonal() * width * 0.5
		var s3 := Vector3(side.x, 0.0, side.y)
		var l0: Vector3
		var r0: Vector3
		if narrow:
			var c0 := _line_ground(a, lift)
			l0 = c0 + s3
			r0 = c0 - s3
		else:
			l0 = _line_ground(a + side, lift)
			r0 = _line_ground(a - side, lift)
		var at := verts.size()
		verts.resize(at + n * 6)
		for k in n:
			var q := a.lerp(b, float(k + 1) / n)
			var l1: Vector3
			var r1: Vector3
			if narrow:
				var c1 := _line_ground(q, lift)
				l1 = c1 + s3
				r1 = c1 - s3
			else:
				l1 = _line_ground(q + side, lift)
				r1 = _line_ground(q - side, lift)
			verts[at] = l0
			verts[at + 1] = r0
			verts[at + 2] = r1
			verts[at + 3] = l0
			verts[at + 4] = r1
			verts[at + 5] = l1
			at += 6
			l0 = l1
			r0 = r1


## Terrain height for lines on the ground, cached on a 25 cm grid: the maze
## preview redraws the whole walk on every tap and the terrain noise is slow.
var _line_heights := {}

func _line_ground(p: Vector2, lift: float) -> Vector3:
	var key := Vector2i(roundi(p.x * 4.0), roundi(p.y * 4.0))
	var h: float = _line_heights.get(key, NAN)
	if is_nan(h):
		h = field.walk_height(key.x * 0.25, key.y * 0.25)
		_line_heights[key] = h
	return Vector3(p.x, h + lift, p.y)


static func _flat_mesh(verts: PackedVector3Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The last few walk meshes by their lines: the preview of a cell off the walk
## is the walk itself, and after a build the new walk is the preview just shown.
var _lines_cache := {}

func _lines_mesh(lines: Array, width: float) -> ArrayMesh:
	if lines.is_empty():
		return null
	var key := [lines, width]
	if _lines_cache.has(key):
		return _lines_cache[key]
	var verts := PackedVector3Array()
	for pts in lines:
		_ribbon(verts, _rounded(pts), width, 0.14, 0.6, true)
	var mesh := _flat_mesh(verts)
	if _lines_cache.size() >= 8:
		_lines_cache.erase(_lines_cache.keys()[0])
	_lines_cache[key] = mesh
	return mesh


## The walk as the enemies take it (corners rounded the same way as SimRoute).
static func _rounded(pts: PackedVector2Array) -> PackedVector2Array:
	return SimRoute.from_points("", pts).points


const WALK_WIDTH := 0.32  # the walk line and its preview (one cached mesh serves both)

## The current walk from each spawn; call when the maze changes.
func refresh_paths() -> void:
	if sim.maze == null:
		return
	var lines := []
	for id in sim.maze.spawns:
		lines.append(sim.routes[id].points)
	_path_line.mesh = _lines_mesh(lines, WALK_WIDTH)


## Show what building on `slot` would do: ghost tower, ring, new walk. `ok`
## colours them; `type_id` "" shows the cell only (before a tower is chosen).
func show_cell(slot: int, type_id: String, ok: bool) -> void:
	var at := slot_world_pos(slot)
	_select_ring.visible = true
	_select_ring.position = at + Vector3(0, 0.7, 0)
	_select_ring.scale = Vector3(sim.maze.cell * 0.62, 1, sim.maze.cell * 0.62)
	(_select_ring.material_override as StandardMaterial3D).albedo_color = OK_COLOR if ok else BAD_COLOR
	var key := "%d|%s|%s" % [slot, type_id, ok]
	if key == _ghost_key:
		return
	_ghost_key = key
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	var lines: Array[PackedVector2Array] = []
	if ok:
		lines = sim.maze.preview_lines(slot)
	_preview_line.mesh = _lines_mesh(lines, WALK_WIDTH) if ok else null
	_preview_line.visible = ok
	_show_walk_length(lines, slot)
	var ring_mat := _range_ring.material_override as StandardMaterial3D
	ring_mat.albedo_color = OK_COLOR if ok else BAD_COLOR
	if type_id == "":
		_range_ring.visible = false
		return
	show_range(at, float(sim.tower_defs[type_id].levels[0].range))
	_ghost = TowerModels.build(type_id, 0)
	_ghost.position = at + Vector3(0, 0.25, 0)
	var mat := _ghost_material(ok)
	for mi in _ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)


var _ghost_mats := {}

## See-through green (may stand) or red (may not) for the ghost tower.
func _ghost_material(ok: bool) -> StandardMaterial3D:
	if not _ghost_mats.has(ok):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(OK_COLOR if ok else BAD_COLOR, 0.38)
		_ghost_mats[ok] = mat
	return _ghost_mats[ok]


func hide_cell() -> void:
	if _ghost_key == "" and _ghost == null:
		return  # nothing shown (every tap deselects first)
	_ghost_key = ""
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	if _preview_line:
		_preview_line.visible = false
	if _walk_label:
		_walk_label.visible = false
	walk_label_text = ""
	var ring_mat := _range_ring.material_override as StandardMaterial3D
	ring_mat.albedo_color = Color(1.0, 0.92, 0.6, 0.8)
	(_select_ring.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.85, 0.35, 0.95)


## "84 m  +12": the walk with a tower on `slot` and the change from now, over
## the middle of the longest preview line.
func _show_walk_length(lines: Array, _slot: int) -> void:
	walk_label_text = ""
	if lines.is_empty():
		_walk_label.visible = false
		return
	# the preview lines are the walk with the new tower (FlowField.walk_length)
	var after := 0.0
	var longest: SimRoute = null
	for pts in lines:
		var r := SimRoute.from_points("", pts)
		after += r.length
		if longest == null or r.length > longest.length:
			longest = r
	if _walk_version != sim.maze.version:
		_walk_version = sim.maze.version
		_walk_now = sim.maze.walk_length()
	var before := _walk_now
	walk_label_text = walk_text(after, before)
	_walk_label.text = walk_label_text
	_walk_label.modulate = PREVIEW_COLOR if after - before > 0.5 else Color(1.0, 0.95, 0.8)
	_walk_label.position = ground(longest.position_at(longest.length * 0.5), 2.2)
	_walk_label.visible = true


var _walk_version := -1
var _walk_now := 0.0


static func walk_text(after: float, before: float) -> String:
	var d := roundi(after - before)
	return "%d m  %s%d" % [roundi(after), "+" if d >= 0 else "−", absi(d)]


## Grid fades in while building or choosing a cell, out during a wave.
func _sync_field(delta: float) -> void:
	var want := 1.0 if sim.state == SimWorld.STATE_BUILD or selected_slot >= 0 else 0.0
	_grid_alpha = move_toward(_grid_alpha, want, delta * 3.0)
	_grid.visible = _grid_alpha > 0.01
	(_grid.material_override as StandardMaterial3D).albedo_color.a = GRID_COLOR.a * _grid_alpha
	(_path_line.material_override as StandardMaterial3D).albedo_color.a = PATH_COLOR.a * lerpf(0.6, 1.0, _grid_alpha)


# ------------------------------------------------------------------ warm-up
# The first time the renderer draws a material on a mesh it compiles pipelines
# (tens to hundreds of ms on a phone): the first goblin, the first tower, the
# first cannon shell would each stutter. prewarm() draws one of everything this
# level can show, for a few frames behind the battle's loading curtain; the
# temporary nodes go again in end_prewarm(). Measured with tools/hitch.tscn.

const PROJECTILE_KINDS := ["arrow", "snipe", "bolt", "shell", "mortar", "fireball", "frost", "vial"]
const FX_LOOKS := ["puff", "debris", "smoke", "shard", "fire", "ring"]
var _warm: Node3D


## Every enemy type this level can field: its waves plus the spawns of splits.
func level_enemy_types() -> Array:
	var types := {}
	for w in sim.level.get("waves", []):
		for g in w.get("groups", []):
			types[String(g.enemy)] = true
	for id in types.keys():
		var split: Dictionary = sim.enemy_defs.get(id, {}).get("split", {})
		if split.has("spawn"):
			types[String(split.spawn)] = true
	return types.keys()


func prewarm(at: Vector3) -> void:
	_warm = Node3D.new()
	_warm.name = "Warmup"
	add_child(_warm)
	var k := [0]
	var spot := func() -> Vector3:  # a small grid around the view's centre
		k[0] += 1
		return at + Vector3((k[0] % 5 - 2) * 2.5, 0.0, (k[0] / 5 % 5 - 2) * 2.5)
	# enemies, full and low detail, and a health bar
	for id in level_enemy_types():
		for low in [false, true]:
			var b := UnitBatch.new(id)
			b.set_low_detail(low)
			_warm.add_child(b)
			b.put(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * UNIT_SCALE), spot.call()), Color(0.3, 1.0, 0.0, 0.5))
			b.flush()
	var bars := UnitBatch.new("")
	bars.multimesh.mesh = _bars.multimesh.mesh
	bars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_warm.add_child(bars)
	bars.put(0, Transform3D(Basis.IDENTITY, at + Vector3(0, 3, 0)), Color(0.5, 0, 0, 0))
	bars.flush()
	# towers: every tier and branch, as built, as batched heads and as merged bodies
	var merge := MeshKit.Merge.new()
	for id in sim.level.towers:
		var def: Dictionary = sim.tower_defs[id]
		var looks := []
		for lv in def.levels.size():
			looks.append([lv, ""])
		for bid in def.get("branches", {}):
			looks.append([def.levels.size(), bid])
		for look in looks:
			var node := TowerModels.build(id, look[0], look[1])
			node.position = spot.call()
			_warm.add_child(node)
			var body := node.get_node_or_null("Body") as MeshInstance3D
			if body:
				merge.add(body.mesh, node.transform * body.transform)
			var head := node.get_node_or_null("Head") as MeshInstance3D
			if head:
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = MultiMesh.new()
				mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
				mmi.multimesh.mesh = head.mesh
				mmi.multimesh.instance_count = 1
				mmi.multimesh.set_instance_transform(0, node.transform * head.transform)
				_warm.add_child(mmi)
	var merged := MeshInstance3D.new()
	merged.mesh = merge.bake()
	_warm.add_child(merged)
	if not sim.level.towers.is_empty():  # the open field's see-through ghost
		var ghost := TowerModels.build(sim.level.towers[0], 0)
		ghost.position = spot.call()
		var mat := _ghost_material(true)
		for mi in ghost.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = mat
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_warm.add_child(ghost)
	# projectiles and their streaks (the batches stay; sync() empties them)
	for kind in PROJECTILE_KINDS:
		if not _proj_batches.has(kind):
			_proj_batch(kind)
		var xf := Transform3D(Basis.IDENTITY, spot.call() + Vector3(0, 2, 0))
		_fill(_proj_batches[kind], [xf])
		if _proj_batches.has(kind + ":streak"):
			_fill(_proj_batches[kind + ":streak"], [xf])
	# effects (the batches stay)
	for look in FX_LOOKS:
		_fx_batch(look).emit(spot.call() + Vector3(0, 1, 0), Vector3.ZERO, 0.3, 0.5, [[0.0, Color(1, 1, 1, 0.5)]])
	# arcane beam, a flash light, floating text, the meteor and its tail, ice
	var beam := MeshInstance3D.new()
	beam.mesh = MeshKit.box(Vector3(0.16, 0.16, 1.0))
	beam.material_override = MeshKit.plain(Color(0.8, 0.5, 1.0), 0.2, 0.0, 3.0)
	beam.position = spot.call() + Vector3(0, 2, 0)
	_warm.add_child(beam)
	var light := OmniLight3D.new()
	light.light_energy = 0.01
	light.omni_range = 10.0
	light.position = at + Vector3(0, 2, 0)
	_warm.add_child(light)
	var label := Label3D.new()
	label.text = "+10"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 40
	label.outline_size = 10
	label.position = at + Vector3(0, 3, 0)
	_warm.add_child(label)
	var rock := MeshInstance3D.new()
	rock.mesh = MeshKit.blob(1.3, 0.3, 71.0, 8)
	rock.material_override = MeshKit.plain(Color(1.0, 0.45, 0.1), 0.5, 0.0, 3.0)
	rock.position = spot.call() + Vector3(0, 3, 0)
	rock.add_child(_meteor_tail())
	_warm.add_child(rock)
	var ice := MeshInstance3D.new()
	ice.mesh = _ice_mesh()
	ice.position = spot.call()
	_warm.add_child(ice)
	# rings and markers that are hidden until the player taps or a wave has flyers
	show_range(at, 8.0)
	_select_ring.visible = true
	_select_ring.position = at + Vector3(0, 0.7, 0)
	for n in [_air_hint, _barrier]:
		if n:
			n.set_meta("warm_was_visible", n.visible)
			n.visible = true


func end_prewarm() -> void:
	if _warm:
		_warm.queue_free()
		_warm = null
	show_range(Vector3.ZERO, 0.0)
	_select_ring.visible = selected_slot >= 0
	for n in [_air_hint, _barrier]:
		if n and n.has_meta("warm_was_visible"):
			n.visible = n.get_meta("warm_was_visible")
			n.remove_meta("warm_was_visible")
