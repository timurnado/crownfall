class_name Ambient
extends Node3D
## Small signs of life that make the battlefield feel inhabited: smoke from
## village chimneys and a few birds wheeling high over the valley. Purely
## visual and cheap: one particle emitter for every chimney together and one
## MultiMesh for every bird (wings flap in bird.gdshader), so two draw calls;
## in the Ashen Lands embers rise off the lava instead of birds.

var _birds: Array = []  # [centre, radius, speed, phase, height, scale]
var _bird_mm: MultiMesh
var _chimneys := PackedVector3Array()
var _t := 0.0


## Call while building; the shared emitter is made when the node enters the tree.
func add_chimney(at: Vector3) -> void:
	_chimneys.append(at)


func _ready() -> void:
	if not _chimneys.is_empty():
		add_child(smoke_from(_chimneys))


## Chimney smoke for every point in one GPU emitter (emission points).
static func smoke_from(points: PackedVector3Array) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 10 * points.size()
	p.lifetime = 6.0
	p.preprocess = 6.0
	var box := AABB(points[0], Vector3.ZERO)
	var img := Image.create(points.size(), 1, false, Image.FORMAT_RGBF)
	for i in points.size():
		img.set_pixel(i, 0, Color(points[i].x, points[i].y, points[i].z))
		box = box.expand(points[i])
	p.visibility_aabb = box.grow(6.0).merge(AABB(box.position + Vector3(0, 12, 0), box.size))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(img)
	pm.emission_point_count = points.size()
	pm.direction = Vector3(0.25, 1, 0.1)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.0
	pm.gravity = Vector3(0.18, 0.12, 0.05)  # drifts with a light breeze
	pm.scale_min = 0.9
	pm.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 2.6))
	var ct := CurveTexture.new()
	ct.curve = grow
	pm.scale_curve = ct
	var fade := Gradient.new()
	fade.set_color(0, Color(0.85, 0.84, 0.82, 0.0))
	fade.add_point(0.12, Color(0.8, 0.79, 0.78, 0.5))
	fade.set_color(fade.get_point_count() - 1, Color(0.85, 0.85, 0.86, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/smoke_puff.png")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.disable_receive_shadows = true
	quad.material = mat
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Frostpeak: snow drifting down over the battlefield, one GPU emitter (one draw
## call) in a box `reach` metres around the centre.
func add_snowfall(reach: float) -> void:
	var p := GPUParticles3D.new()
	p.name = "Snowfall"
	p.amount = 900
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.position = Vector3(0, 26, 0)
	p.visibility_aabb = AABB(Vector3(-reach, -30, -reach), Vector3(reach * 2.0, 36, reach * 2.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(reach, 2.0, reach)
	pm.direction = Vector3(0.3, -1, 0.15)
	pm.spread = 12.0
	pm.initial_velocity_min = 2.2
	pm.initial_velocity_max = 3.4
	pm.gravity = Vector3(0, -0.2, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.5
	pm.turbulence_noise_scale = 6.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.08, Color(1, 1, 1, 0.9))
	fade.add_point(0.9, Color(1, 1, 1, 0.9))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.95, 0.97, 1.0)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = mat
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


## Ashen Lands: sparks drifting up off the lava flow, one GPU emitter (one draw
## call) seeded at points along the river line inside `reach` of the centre.
func add_embers(river: PackedVector2Array, reach: float) -> void:
	var pts := PackedVector3Array()
	for i in river.size() - 1:
		var a := river[i]
		var b := river[i + 1]
		var steps := maxi(1, int(a.distance_to(b) / 4.0))
		for s in steps:
			var p := a.lerp(b, float(s) / steps)
			if absf(p.x) < reach and absf(p.y) < reach:
				pts.append(Vector3(p.x, TerrainField.WATER_Y + 0.2, p.y))
	if pts.is_empty():
		return
	var p := GPUParticles3D.new()
	p.name = "Embers"
	p.amount = mini(4 * pts.size(), 400)
	p.lifetime = 3.5
	p.preprocess = 3.5
	var box := AABB(pts[0], Vector3.ZERO)
	var img := Image.create(pts.size(), 1, false, Image.FORMAT_RGBF)
	for i in pts.size():
		img.set_pixel(i, 0, Color(pts[i].x, pts[i].y, pts[i].z))
		box = box.expand(pts[i])
	p.visibility_aabb = box.grow(4.0).merge(AABB(box.position + Vector3(0, 10, 0), box.size))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(img)
	pm.emission_point_count = pts.size()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0.25, 0.3, 0.1)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.75, 0.3, 1.0))
	fade.set_color(fade.get_point_count() - 1, Color(0.9, 0.25, 0.05, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.1)
	mat.emission_energy_multiplier = 2.5
	quad.material = mat
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


func add_birds(centre: Vector3, count: int, rng: RandomNumberGenerator) -> void:
	var a := MeshKit.Assembly.new()
	var none := MeshKit.plain(Color.WHITE)
	a.add(MeshKit.box(Vector3(0.18, 0.12, 0.55)), Transform3D.IDENTITY, none)
	for side in [-1.0, 1.0]:
		a.add(MeshKit.box(Vector3(0.9, 0.04, 0.32)), MeshKit.at(Vector3(side * 0.48, 0, 0.02)), none)
	var mesh := a.bake()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/world/bird.gdshader")
	mesh.surface_set_material(0, mat)
	_bird_mm = MultiMesh.new()
	_bird_mm.transform_format = MultiMesh.TRANSFORM_3D
	_bird_mm.use_colors = true  # white: custom data alone renders garbage colours on OpenGL (see UnitBatch)
	_bird_mm.use_custom_data = true
	_bird_mm.mesh = mesh
	_bird_mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Birds"
	mmi.multimesh = _bird_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # high up: a speck, not worth a shadow draw
	add_child(mmi)
	for i in count:
		_bird_mm.set_instance_color(i, Color.WHITE)
		_birds.append([centre + Vector3(rng.randf_range(-25, 25), 0, rng.randf_range(-25, 25)), rng.randf_range(14.0, 30.0),
			rng.randf_range(0.12, 0.22) * (1.0 if i % 2 == 0 else -1.0), rng.randf() * TAU, rng.randf_range(24.0, 34.0), rng.randf_range(1.0, 1.4)])
	_process(0.0)
	# The flock wheels inside a known volume: a fixed bound avoids recomputing it.
	_bird_mm.custom_aabb = AABB(centre + Vector3(-60, 18, -60), Vector3(120, 22, 120))


func _process(delta: float) -> void:
	_t += delta
	for i in _birds.size():
		var b: Array = _birds[i]
		var c: Vector3 = b[0]
		var r: float = b[1]
		var w: float = b[2]
		var a: float = b[3] + _t * w
		var pos := c + Vector3(cos(a) * r, b[4] + sin(_t * 0.5 + b[3]) * 1.5, sin(a) * r)
		var vel := Vector3(-sin(a), 0, cos(a)) * signf(w)
		var basis := Basis.looking_at(vel, Vector3.UP).rotated(vel, -signf(w) * 0.35).scaled(Vector3.ONE * float(b[5]))
		_bird_mm.set_instance_transform(i, Transform3D(basis, pos))
		# flap for a while, then glide
		var flap := sin(_t * 9.0 + b[3] * 3.0) * (0.55 if fmod(_t + b[3], 5.0) < 2.2 else 0.08)
		_bird_mm.set_instance_custom_data(i, Color(flap, 0, 0, 0))
