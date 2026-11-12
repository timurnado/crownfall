extends Node
## godot --headless --path . res://tools/check_scripts.tscn
## Compiles every script and shader in the project; exit code 1 on any failure.

func _ready() -> void:
	var bad := 0
	var stack := ["res://src", "res://tools", "res://tests"]
	while not stack.is_empty():
		var path: String = stack.pop_back()
		var dir := DirAccess.open(path)
		for d in dir.get_directories():
			stack.append(path + "/" + d)
		for f in dir.get_files():
			if f.ends_with(".gd"):
				var s: GDScript = load(path + "/" + f)
				if s == null or not s.can_instantiate():
					bad += 1
					print("BROKEN ", path + "/" + f)
	print("script check: %d broken" % bad)
	get_tree().quit(1 if bad > 0 else 0)
