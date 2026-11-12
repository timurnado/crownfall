extends SceneTree
## Minimal headless test runner:  godot --headless --path . -s tests/run_tests.gd
## Runs every `test_*` method of every tests/test_*.gd script. Exit code = failures.

func _init() -> void:
	var failures := 0
	var count := 0
	var dir := DirAccess.open("res://tests")
	var files := Array(dir.get_files())
	files.sort()
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")):
			continue
		var script: GDScript = load("res://tests/" + f)
		var inst: Object = script.new()
		for m in inst.get_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			count += 1
			inst.set("fails", PackedStringArray())
			inst.call(name)
			var fails: PackedStringArray = inst.get("fails")
			if fails.is_empty():
				print("  ok    %s::%s" % [f, name])
			else:
				failures += 1
				print("  FAIL  %s::%s" % [f, name])
				for msg in fails:
					print("          " + msg)
	print("%d tests, %d failed" % [count, failures])
	quit(1 if failures > 0 else 0)
