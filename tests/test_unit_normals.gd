extends TestBase
## Every enemy mesh needs unit normals that point outward (the generated files
## carry none: units had no shading), and a white instance colour next to the
## custom data (without it the OpenGL renderer multiplied units by garbage).


func test_every_unit_mesh_has_outward_normals() -> void:
	for id in UnitModels.GAIT:
		for m: Mesh in [UnitModels.mesh(id), UnitModels.low_mesh(id)]:
			var a := m.surface_get_arrays(0)
			var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			check(a[Mesh.ARRAY_NORMAL] != null, "%s has normals" % id)
			if a[Mesh.ARRAY_NORMAL] == null:
				continue
			var nor: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var bad := 0
			for n in nor:
				if not n.is_finite() or absf(n.length() - 1.0) > 0.05:
					bad += 1
			check(bad <= nor.size() / 100, "%s: %d of %d normals are not unit length" % [id, bad, nor.size()])
			# the topmost vertices face up more than down
			var top := m.get_aabb().end.y - 0.04 * m.get_aabb().size.y
			var up := 0.0
			for i in pos.size():
				if pos[i].y > top:
					up += nor[i].y
			check(up > 0.0, "%s: normals point outward" % id)


func test_unit_batches_carry_a_white_instance_colour() -> void:
	var b := UnitBatch.new("goblin_runner")
	b.put(1, Transform3D(Basis.IDENTITY, Vector3(1, 2, 3)), Color(0.25, 1.0, 2.0, 0.5))
	b.flush()
	check(b.multimesh.use_colors, "instance colours are on")
	eq(b.multimesh.buffer.size(), b.multimesh.instance_count * UnitBatch.FLOATS, "buffer layout")
	eq(b._data.slice(12, 20), PackedFloat32Array([1, 1, 1, 1, 0.25, 1.0, 2.0, 0.5]), "white, then the custom data")
	b.free()
