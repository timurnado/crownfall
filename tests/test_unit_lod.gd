extends TestBase
## Low-detail enemy meshes (far zoom, big crowds): every generated enemy has one,
## it is far lighter and lines up with the full model.

func test_every_generated_enemy_has_a_light_low_mesh() -> void:
	for id in db().enemies:
		if not UnitModels.has_generated(id):
			continue
		if UnitModels.is_glb(id):
			check(ResourceLoader.exists(UnitModels.LOD_PATH % id), "%s has a low-detail model" % id)
		else:
			check(id in UnitModels.CODE_MODELS, "%s is built in code" % id)
		var full := UnitModels.mesh(id)
		var low := UnitModels.low_mesh(id)
		check(low != full, "%s low mesh is its own" % id)
		var nf := full.get_faces().size() / 3
		var nl := low.get_faces().size() / 3
		check(nl > 0 and nl <= nf * 0.4, "%s low mesh is light (%d of %d triangles)" % [id, nl, nf])
		var a := full.get_aabb()
		var b := low.get_aabb()
		check(absf(a.size.y - b.size.y) < a.size.y * 0.08, "%s low mesh keeps the height" % id)
		check(b.position.y > -0.15 and absf(b.get_center().x - a.get_center().x) < 0.2, "%s low mesh stands where the full one does" % id)


func test_batch_switches_detail_and_counts_cost() -> void:
	var id := "orc_guard"
	var b := UnitBatch.new(id)
	b.put(1, Transform3D.IDENTITY, Color())
	b.put(2, Transform3D.IDENTITY, Color())
	var tris := UnitModels.mesh(id).get_faces().size() / 3
	var passes := 1 if b.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else 2
	eq(b.full_cost(), 2 * tris * passes, "cost counts every unit and the shadow pass")
	b.set_low_detail(true)
	check(b.multimesh.mesh == UnitModels.low_mesh(id), "low detail draws the low mesh")
	b.set_low_detail(false)
	check(b.multimesh.mesh == UnitModels.mesh(id), "full detail draws the full mesh")
	b.drop(1)
	eq(b.count(), 1, "dropped unit is gone")
	b.free()


func test_lava_models_glow_at_both_detail_levels() -> void:
	# The Cinder Colossus and its spawn are generated models whose lava cracks are
	# marked to glow (vertex alpha 0.85); the low mesh keeps the marks, and both
	# walk with the unit shader, which dims the glow when they are quenched.
	for id in UnitModels.GLOWS:
		check(db().enemies.has(id), "%s is a real enemy" % id)
		check(UnitModels.has_generated(id), "%s has a generated model" % id)
		for m in [UnitModels.mesh(id), UnitModels.low_mesh(id)]:
			var cols: PackedColorArray = m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var glow := 0
			for c in cols:
				if c.a > 0.8 and c.a < 0.9:
					glow += 1
			check(glow > cols.size() * 0.02 and glow < cols.size() * 0.5, "%s: some of it glows (%d of %d vertices)" % [id, glow, cols.size()])
		var a := UnitModels.mesh(id).get_aabb()
		near(a.size.y, UnitModels.height(id), "%s: height" % id, 0.05)
		check(a.position.y > -0.15, "%s: feet on the ground" % id)
		check(a.size.z >= a.size.x * 0.9 if UnitModels.gait(id).get("quad", 0.0) > 0.5 else a.size.x > a.size.z, "%s faces +Z" % id)
		var tris := UnitModels.mesh(id).get_faces().size() / 3
		check(tris <= 3100, "%s: %d triangles (boss budget 3000)" % [id, tris])
		var b := UnitBatch.new(id)
		check(b.material_override is ShaderMaterial, "%s: walks with the unit shader" % id)
		b.free()
