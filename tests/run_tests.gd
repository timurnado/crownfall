extends SceneTree
## Minimal headless test runner:  godot --headless --path . -s tests/run_tests.gd [-- name ...]
## Runs every `test_*` method of every tests/test_*.gd script. Exit code = failures.
## A script error is a failure too: one while loading a test file (compile errors,
## a dependency that does not compile) fails that file, one inside a test method
## (an invalid call, a missing function) fails that test, even though GDScript
## carries on after it.


## Collects script errors (and "failed to load" engine errors) as they are logged.
class ErrorTrap extends Logger:
	var errors := PackedStringArray()
	var _lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var is_script := error_type == ERROR_TYPE_SCRIPT
		if not is_script and not code.begins_with("Failed to load script"):
			return
		var what := rationale if rationale != "" else code
		_lock.lock()
		errors.append("script error: %s (%s:%d %s)" % [what, file.get_file(), line, function])
		_lock.unlock()

	func take() -> PackedStringArray:
		_lock.lock()
		var out := errors
		errors = PackedStringArray()
		_lock.unlock()
		return out


func _init() -> void:
	var trap := ErrorTrap.new()
	OS.add_logger(trap)
	var failures := 0
	var count := 0
	var dir := DirAccess.open("res://tests")
	var files := Array(dir.get_files())
	files.sort()
	var only := OS.get_cmdline_user_args()  # optional: -- test_open_field (file name parts)
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")):
			continue
		if not only.is_empty() and not Array(only).any(func(o): return o in f):
			continue
		trap.take()
		var script: GDScript = load("res://tests/" + f)
		var load_errors := trap.take()
		if script == null or not script.can_instantiate() or not load_errors.is_empty():
			count += 1
			failures += 1
			print("  FAIL  %s (does not load)" % f)
			for msg in load_errors:
				print("          " + msg)
			continue
		var inst: Object = script.new()
		for m in inst.get_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			count += 1
			inst.set("fails", PackedStringArray())
			trap.take()
			inst.call(name)
			var fails: PackedStringArray = inst.get("fails")
			fails.append_array(trap.take())
			if fails.is_empty():
				print("  ok    %s::%s" % [f, name])
			else:
				failures += 1
				print("  FAIL  %s::%s" % [f, name])
				for msg in fails:
					print("          " + msg)
	OS.remove_logger(trap)
	print("%d tests, %d failed" % [count, failures])
	quit(1 if failures > 0 else 0)
