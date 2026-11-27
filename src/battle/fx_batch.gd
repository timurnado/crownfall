class_name FxBatch
extends MultiMeshInstance3D
## Every live particle of one look (smoke, debris, sparks, rings...) in one
## MultiMesh, so a battle costs one draw call per look however many hits are on
## screen (per-hit particle nodes cost one each). Simulated on the CPU: a few
## hundred particles at most, colour and fade per instance.

enum Orient {TUMBLE, BILLBOARD, ALONG_VELOCITY, FLAT}

const FIELDS := 13  # pos(3) vel(3) age life size s0 s1 spin_angle spin_speed

var orient := Orient.TUMBLE
var gravity := Vector3.ZERO
var damping := 0.0
var cap := 256
var ease_out := false  # scale curve: ease-out cubic (rings) instead of linear

var _n := 0
var _f := PackedFloat32Array()       # FIELDS per particle
var _axis := PackedVector3Array()    # tumble axis per particle
var _ramp: Array = []                # per particle: [[t, Color], ...] colour over life
var _shrink := PackedFloat32Array()  # per particle: fraction of life after which it shrinks to 0 (1 = never)


func _init(mesh: Mesh, material: Material, how: Orient, max_particles := 256) -> void:
	orient = how
	cap = max_particles
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = cap
	multimesh.visible_instance_count = 0
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Particles fly anywhere over the map: skip per-frame bounds work.
	custom_aabb = AABB(Vector3(-300, -50, -300), Vector3(600, 200, 600))
	_f.resize(cap * FIELDS)
	_axis.resize(cap)
	_ramp.resize(cap)
	_shrink.resize(cap)
	visible = false


## Changes how many particles of this look may live at once (before any is emitted).
func set_cap(max_particles: int) -> void:
	cap = max_particles
	multimesh.instance_count = cap
	multimesh.visible_instance_count = 0
	_n = 0
	_f.resize(cap * FIELDS)
	_axis.resize(cap)
	_ramp.resize(cap)
	_shrink.resize(cap)


## Adds one particle. `ramp`: colour over life as [[t, Color], ...] (shared, not copied).
## Scale goes from size * s0 to size * s1 over the life; with `shrink_after` < 1 it
## then falls to zero over the rest of the life.
func emit(pos: Vector3, vel: Vector3, life: float, size: float, ramp: Array, s0 := 1.0, s1 := 1.0, spin := 0.0, shrink_after := 1.0) -> void:
	if _n >= cap:
		return
	var i := _n * FIELDS
	_f[i] = pos.x
	_f[i + 1] = pos.y
	_f[i + 2] = pos.z
	_f[i + 3] = vel.x
	_f[i + 4] = vel.y
	_f[i + 5] = vel.z
	_f[i + 6] = 0.0
	_f[i + 7] = maxf(life, 0.01)
	_f[i + 8] = size
	_f[i + 9] = s0
	_f[i + 10] = s1
	_f[i + 11] = randf() * TAU
	_f[i + 12] = spin
	_axis[_n] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() if spin != 0.0 else Vector3.UP
	_ramp[_n] = ramp
	_shrink[_n] = shrink_after
	_n += 1


func count() -> int:
	return _n


func _process(delta: float) -> void:
	if _n == 0:
		if visible:
			visible = false
		return
	var damp := maxf(0.0, 1.0 - damping * delta)
	var k := 0
	while k < _n:
		var i := k * FIELDS
		var age := _f[i + 6] + delta
		var life := _f[i + 7]
		if age >= life:
			_remove(k)
			continue
		_f[i + 6] = age
		var v := Vector3(_f[i + 3], _f[i + 4], _f[i + 5]) * damp + gravity * delta
		_f[i + 3] = v.x
		_f[i + 4] = v.y
		_f[i + 5] = v.z
		var p := Vector3(_f[i] + v.x * delta, _f[i + 1] + v.y * delta, _f[i + 2] + v.z * delta)
		_f[i] = p.x
		_f[i + 1] = p.y
		_f[i + 2] = p.z
		var t := age / life
		var e := 1.0 - pow(1.0 - t, 3.0) if ease_out else t
		var s := _f[i + 8] * lerpf(_f[i + 9], _f[i + 10], e)
		var sh := _shrink[k]
		if t > sh:
			s *= 1.0 - (t - sh) / maxf(1.0 - sh, 0.001)
		var b: Basis
		match orient:
			Orient.TUMBLE:
				_f[i + 11] += _f[i + 12] * delta
				b = Basis(_axis[k], _f[i + 11])
			Orient.ALONG_VELOCITY:
				if v.length_squared() > 0.0001:
					var y := v.normalized()
					var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
					b = Basis(x, y, x.cross(y))
				else:
					b = Basis.IDENTITY
			_:
				b = Basis.IDENTITY
		multimesh.set_instance_transform(k, Transform3D(b.scaled(Vector3.ONE * maxf(s, 0.0001)), p))
		multimesh.set_instance_color(k, _sample(_ramp[k], t))
		k += 1
	multimesh.visible_instance_count = _n
	visible = _n > 0


func _remove(k: int) -> void:
	_n -= 1
	if k == _n:
		return
	var a := k * FIELDS
	var b := _n * FIELDS
	for j in FIELDS:
		_f[a + j] = _f[b + j]
	_axis[k] = _axis[_n]
	_ramp[k] = _ramp[_n]
	_shrink[k] = _shrink[_n]


static func _sample(ramp: Array, t: float) -> Color:
	if ramp.size() == 1 or t <= float(ramp[0][0]):
		return ramp[0][1]
	for j in range(1, ramp.size()):
		if t <= float(ramp[j][0]):
			var a: Array = ramp[j - 1]
			var b: Array = ramp[j]
			return (a[1] as Color).lerp(b[1], (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001))
	return ramp[ramp.size() - 1][1]
