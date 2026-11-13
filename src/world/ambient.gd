class_name Ambient
extends Node3D
## Small signs of life that make the battlefield feel inhabited: smoke from
## village chimneys and a few birds wheeling high over the valley. Purely
## visual and cheap (one particle emitter per chimney, a handful of birds).

var _birds: Array = []  # [node, centre, radius, speed, phase, height, wing]
var _t := 0.0


static func smoke(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 10
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.position = at
	p.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 14, 12))
	var pm := ParticleProcessMaterial.new()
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


func add_birds(centre: Vector3, count: int, rng: RandomNumberGenerator) -> void:
	var body := MeshKit.plain(Color(0.12, 0.11, 0.1), 0.9)
	for i in count:
		var bird := Node3D.new()
		var torso := MeshInstance3D.new()
		torso.mesh = MeshKit.box(Vector3(0.18, 0.12, 0.55))
		torso.material_override = body
		torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # high up: a speck, not worth a shadow draw
		bird.add_child(torso)
		var wings := Node3D.new()
		bird.add_child(wings)
		for side in [-1.0, 1.0]:
			var w := MeshInstance3D.new()
			w.mesh = MeshKit.box(Vector3(0.9, 0.04, 0.32))
			w.material_override = body
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			w.position = Vector3(side * 0.48, 0, 0.02)
			var hinge := Node3D.new()
			hinge.name = "L" if side < 0 else "R"
			hinge.add_child(w)
			wings.add_child(hinge)
		bird.scale = Vector3.ONE * rng.randf_range(1.0, 1.4)
		add_child(bird)
		_birds.append([bird, centre + Vector3(rng.randf_range(-25, 25), 0, rng.randf_range(-25, 25)), rng.randf_range(14.0, 30.0),
			rng.randf_range(0.12, 0.22) * (1.0 if i % 2 == 0 else -1.0), rng.randf() * TAU, rng.randf_range(24.0, 34.0), wings])


func _process(delta: float) -> void:
	_t += delta
	for b in _birds:
		var node: Node3D = b[0]
		var c: Vector3 = b[1]
		var r: float = b[2]
		var w: float = b[3]
		var a: float = b[4] + _t * w
		var pos := c + Vector3(cos(a) * r, b[5] + sin(_t * 0.5 + b[4]) * 1.5, sin(a) * r)
		var vel := Vector3(-sin(a), 0, cos(a)) * signf(w)
		node.position = pos
		node.basis = Basis.looking_at(vel, Vector3.UP).rotated(vel, -signf(w) * 0.35)
		# flap for a while, then glide
		var flap := sin(_t * 9.0 + b[4] * 3.0) * (0.55 if fmod(_t + b[4], 5.0) < 2.2 else 0.08)
		var wings: Node3D = b[6]
		wings.get_node("L").rotation.z = -flap
		wings.get_node("R").rotation.z = flap
