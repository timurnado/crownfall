extends TestBase
## Hunyuan3D-2mini enemy models live apart from the TripoSR ones (licence: not for
## the EU, the UK or South Korea) and are drawn only when one setting is on.

const BOSSES := ["warlord", "cinder_colossus", "ancient_dragon"]


func _hy_ids() -> Array:
	var out := []
	for id in db().enemies:
		if ResourceLoader.exists(UnitModels.HY_PATH % id):
			out.append(id)
	return out


func test_setting_is_off_by_default() -> void:
	check(not bool(ProjectSettings.get_setting(UnitModels.HY_SETTING, true)), "project setting %s is off" % UnitModels.HY_SETTING)
	UnitModels.set_hunyuan(false)
	for id in _hy_ids():
		check(not UnitModels.is_hunyuan(id), "%s draws its TripoSR model while the setting is off" % id)
		eq(UnitModels.glb_path(id), UnitModels.GLB_PATH % id, "%s path is the TripoSR one" % id)


func test_every_hunyuan_model_is_complete_and_in_budget() -> void:
	var ids := _hy_ids()
	check(not ids.is_empty(), "at least one Hunyuan model exists")
	UnitModels.set_hunyuan(true)
	for id in ids:
		check(UnitModels.is_hunyuan(id), "%s switches to Hunyuan" % id)
		check(ResourceLoader.exists(UnitModels.HY_LOD_PATH % id), "%s has a low-detail Hunyuan model" % id)
		check(ResourceLoader.exists(UnitModels.GLB_PATH % id), "%s keeps its TripoSR model for builds without Hunyuan" % id)
		check(UnitModels.HY_RATIO.has(id), "%s has a measured brightness ratio" % id)
		var full := UnitModels.mesh(id)
		var low := UnitModels.low_mesh(id)
		var nf := full.get_faces().size() / 3
		var nl := low.get_faces().size() / 3
		check(nf <= (3100 if id in BOSSES else 1550), "%s: %d triangles in budget" % [id, nf])
		check(nl > 0 and nl <= nf * 0.4, "%s low mesh is light (%d of %d)" % [id, nl, nf])
		var a := full.get_aabb()
		near(a.size.y, UnitModels.height(id), "%s: height" % id, 0.05)
		check(a.position.y > -0.15, "%s: feet on the ground" % id)
		check(absf(low.get_aabb().size.y - a.size.y) < a.size.y * 0.08, "%s low mesh keeps the height" % id)
		var b := UnitBatch.new(id)
		check(b.material_override is ShaderMaterial, "%s walks with the unit shader" % id)
		b.free()
	UnitModels.set_hunyuan(false)


func test_switching_back_restores_triposr_meshes() -> void:
	var ids := _hy_ids()
	if ids.is_empty():
		return
	var id: String = ids[0]
	UnitModels.set_hunyuan(false)
	var tri := UnitModels.mesh(id).get_faces().size()
	UnitModels.set_hunyuan(true)
	var hy := UnitModels.mesh(id)
	UnitModels.set_hunyuan(false)
	eq(UnitModels.mesh(id).get_faces().size(), tri, "%s: TripoSR mesh again after switching off" % id)
	check(UnitModels.mesh(id) != hy, "%s: cache cleared on switch" % id)
