extends Node
## Dev tool: stutter hunt on the main menu background. Shows the title page over
## the orbiting Greenvale castle for `seconds` of real time and times every frame,
## as `tools/hitch.tscn` does for a battle.
##   godot --path . --resolution 1280x720 res://tools/menu_hitch.tscn -- [quality=medium] [seconds=60] [ab=1]
## ab=1: afterwards, GPU time over 4 s with one part of the scene turned off at a
## time (sun shadow, the battlefield trees' shadows, grass tufts and pebbles,
## outer trees, glow), to see what the background costs.
## Prints frame count, mean, 99th percentile, worst, every frame over 33 ms with
## its pipeline compilations and render CPU/GPU time, draw calls and triangles.
## Vsync stays on as on a phone; max fps 60.

const HITCH_MS := 33.0
const COMPILE_MONITORS := [
	Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
	Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
	Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
]

var args := {"quality": "medium", "seconds": "60"}
var frames := PackedFloat32Array()
var gpu := PackedFloat32Array()
var hitches := []
var _last_us := 0
var _last_compiles := 0
var _running := false
var _t0 := 0.0
var _vp: RID


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	Engine.max_fps = 60
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	Game.set_quality(args.quality)
	var c0 := _compiles()
	var t_load := Time.get_ticks_usec()
	add_child(MenuScreen.new())
	await RenderingServer.frame_post_draw
	var load_ms := (Time.get_ticks_usec() - t_load) / 1000.0
	var load_compiles := _compiles() - c0
	await get_tree().process_frame
	_last_us = Time.get_ticks_usec()
	_last_compiles = _compiles()
	_t0 = Time.get_ticks_msec() / 1000.0
	_running = true
	while Time.get_ticks_msec() / 1000.0 - _t0 < float(args.seconds):
		await get_tree().process_frame
	_running = false
	_report(load_ms, load_compiles)
	if args.get("ab", "0") == "1":
		await _ab()
	get_tree().quit()


func _ab() -> void:
	var world: Node = get_child(0).get_node("World")
	var sun: DirectionalLight3D = world.get_node("Sun")
	var env: Environment = (world.get_children().filter(func(n): return n is WorldEnvironment)[0] as WorldEnvironment).environment
	var geo: Array = []
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		geo.append(n)
	print("  A/B, gpu mean over 4 s:")
	print("    as is                  %.2f ms" % await _gpu_mean())
	sun.shadow_enabled = false
	print("    no sun shadow          %.2f ms" % await _gpu_mean())
	sun.shadow_enabled = true
	var casters := geo.filter(func(g): return g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and g is MultiMeshInstance3D)
	for g in casters:
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("    no vegetation shadows  %.2f ms (%d multimeshes)" % [await _gpu_mean(), casters.size()])
	for g in casters:
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for d in [120.0, 90.0]:
		var keep := sun.directional_shadow_max_distance
		sun.directional_shadow_max_distance = d
		print("    shadow distance %3.0f m  %.2f ms" % [d, await _gpu_mean()])
		sun.directional_shadow_max_distance = keep
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	print("    one shadow split       %.2f ms" % await _gpu_mean())
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	for pre in ["GrassTufts", "Pebbles"]:
		var n := world.get_node_or_null(pre)
		if n:
			n.visible = false
			print("    no %-18s  %.2f ms" % [pre, await _gpu_mean()])
			n.visible = true
	var outer := geo.filter(func(g): return g is MultiMeshInstance3D and not String(g.name).ends_with("_0_0") and String(g.name).contains("_"))
	for g in outer:
		g.visible = false
	print("    no outer scenery       %.2f ms (%d multimeshes)" % [await _gpu_mean(), outer.size()])
	for g in outer:
		g.visible = true
	env.glow_enabled = false
	print("    no glow                %.2f ms" % await _gpu_mean())
	env.glow_enabled = true


func _gpu_mean() -> float:
	for i in 20:
		await get_tree().process_frame
	var sum := 0.0
	var n := 0
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 4000:
		await get_tree().process_frame
		sum += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
		n += 1
	return sum / maxf(1.0, n)


func _process(_delta: float) -> void:
	if not _running:
		return
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0
	_last_us = now
	frames.append(ms)
	var g := RenderingServer.viewport_get_measured_render_time_gpu(_vp)
	gpu.append(g)
	var c := _compiles()
	var new_compiles := c - _last_compiles
	_last_compiles = c
	if ms > HITCH_MS:
		hitches.append({"t": Time.get_ticks_msec() / 1000.0 - _t0, "ms": ms, "compiles": new_compiles,
			"process": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			"cpu": RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu(),
			"gpu": g})


func _compiles() -> int:
	var n := 0
	for m in COMPILE_MONITORS:
		n += int(Performance.get_monitor(m))
	return n


func _report(load_ms: float, load_compiles: int) -> void:
	var sorted := frames.duplicate()
	sorted.sort()
	var n := sorted.size()
	var mean := 0.0
	for f in sorted:
		mean += f
	mean /= maxf(1.0, n)
	var gsorted := gpu.duplicate()
	gsorted.sort()
	var gmean := 0.0
	for f in gsorted:
		gmean += f
	gmean /= maxf(1.0, gsorted.size())
	var p99 := sorted[int(n * 0.99)] if n > 0 else 0.0
	var worst := sorted[n - 1] if n > 0 else 0.0
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	print("menu  %s  %s: %d frames, mean %.1f ms, p99 %.1f ms, worst %.1f ms, %d over 33 ms; gpu mean %.2f ms, p99 %.2f ms; %d draws, %dk triangles; load %.0f ms (%d pipeline compiles)" % [
		RenderingServer.get_video_adapter_name(), args.quality, n, mean, p99, worst, hitches.size(),
		gmean, gsorted[int(gsorted.size() * 0.99)] if gsorted.size() > 0 else 0.0, draws, tris / 1000, load_ms, load_compiles])
	for h in hitches:
		print("  hitch t=%6.1fs %6.1f ms  compiles %3d  (last frame: process %.1f ms, render cpu %.1f, gpu %.1f)" % [
			h.t, h.ms, h.compiles, h.process, h.cpu, h.gpu])
