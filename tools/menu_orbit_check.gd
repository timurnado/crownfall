extends Node
## Menu orbit smoothness: the camera heading must advance evenly every frame
## (a scripted yaw that fights the camera's own easing jitters).
## godot --headless --path . --fixed-fps 60 res://tools/menu_orbit_check.tscn

var _menu: MenuScreen
var _last := INF
var _steps: Array[float] = []


func _ready() -> void:
	_menu = MenuScreen.new()
	add_child(_menu)


func _process(_delta: float) -> void:
	var y: float = _menu._cam.camera.global_rotation_degrees.y
	if _last != INF:
		_steps.append(absf(wrapf(y - _last, -180.0, 180.0)))
	_last = y
	if _steps.size() >= 2400:
		var tail := _steps.slice(30)
		var lo: float = tail.min()
		var hi: float = tail.max()
		print("yaw step per frame: min %.4f max %.4f" % [lo, hi])
		print("PASS" if hi - lo < 0.01 else "FAIL: uneven orbit")
		get_tree().quit(0 if hi - lo < 0.01 else 1)
