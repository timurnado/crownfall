extends TestBase
## Low-detail enemy meshes (far zoom, big crowds): every generated enemy has one,
## it is far lighter and lines up with the full model.

func test_every_generated_enemy_has_a_light_low_mesh() -> void:
	for id in db().enemies:
		if not UnitModels.has_generated(id):
			continue
		check(ResourceLoader.exists(UnitModels.LOD_PATH % id), "%s has a low-detail model" % id)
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
