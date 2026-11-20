class_name StrategyCamera
extends Node3D
## High-angle strategy camera rig. Knows nothing about gameplay: it is driven
## through pan/zoom calls (from any input source) and clamps itself to bounds.
## Every tunable is exported so angle, lens and limits can be adjusted per
## level or per device without touching other systems.

@export var pitch_deg := 54.0          ## 90 = straight down
@export var yaw_deg := 0.0
@export var fov_deg := 30.0            ## narrow lens: little distortion, real depth
@export var orthographic := false      ## kept switchable for comparison
@export var min_distance := 60.0
@export var max_distance := 165.0
@export var distance := 115.0
@export var bounds := Rect2(-50, -46, 102, 92)   ## focus point limits on the ground (x, z)
@export var smoothing := 12.0
@export var focus_height := 1.0

var focus := Vector2.ZERO
var _glide := Vector2.ZERO  # screen pixels per second, decays
var camera := Camera3D.new()
var _target_focus := Vector2.ZERO
var _target_distance := 115.0
var _shake := 0.0        # metres of jitter now, decays
var north_yaw := 0.0     # the level's own heading (yaw_deg from its data): "north" for the reset button
var _target_yaw := 0.0
var _shake_decay := 1.0


func _ready() -> void:
	add_child(camera)
	camera.current = true
	camera.near = 2.0
	camera.far = 900.0
	_target_distance = distance
	_target_yaw = yaw_deg
	north_yaw = yaw_deg
	_apply()


func configure(cfg: Dictionary) -> void:
	if cfg.has("bounds"):
		var b: Array = cfg.bounds
		bounds = Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])
	if cfg.has("focus"):
		jump_to(Vector2(cfg.focus[0], cfg.focus[1]))
	for key in ["pitch_deg", "yaw_deg", "fov_deg", "min_distance", "max_distance", "distance"]:
		if cfg.has(key):
			set(key, float(cfg[key]))
	_target_distance = distance
	north_yaw = yaw_deg
	_target_yaw = yaw_deg
	_apply()


## Turn the view about the focus point (two-finger twist, Q / E, right drag).
## Positive turns the map clockwise on screen.
func rotate_by(degrees: float) -> void:
	_target_yaw = wrapf(_target_yaw + degrees, -180.0, 180.0)


## Back to the level's own heading (the compass button).
func reset_north() -> void:
	_target_yaw = north_yaw


## Degrees the view is turned away from the level's heading, -180..180.
func turned() -> float:
	return wrapf(_target_yaw - north_yaw, -180.0, 180.0)


func is_turned() -> bool:
	return absf(turned()) > 0.5


## Set the heading at once, with no easing (scripted orbits such as the menu).
func snap_yaw(degrees: float) -> void:
	yaw_deg = wrapf(degrees, -180.0, 180.0)
	_target_yaw = yaw_deg


func jump_to(p: Vector2) -> void:
	focus = _clamp_focus(p)
	_target_focus = focus


## Drag the ground under the finger: screen delta in pixels.
func pan_pixels(delta: Vector2) -> void:
	var vp_h := float(get_viewport().get_visible_rect().size.y)
	var world_per_px := 2.0 * distance * tan(deg_to_rad(fov_deg) * 0.5) / vp_h
	var yaw := deg_to_rad(yaw_deg)
	var right := Vector2(cos(yaw), -sin(yaw))
	var fwd := Vector2(sin(yaw), cos(yaw))
	var move := -right * delta.x * world_per_px - fwd * delta.y * world_per_px / sin(deg_to_rad(pitch_deg))
	_target_focus = _clamp_focus(_target_focus + move)


## Keeps the map gliding after a swipe, slowing down smoothly.
func fling(velocity_px: Vector2) -> void:
	_glide = velocity_px.limit_length(3500.0)


func stop_glide() -> void:
	_glide = Vector2.ZERO


## Zooms toward a ground point: in close if we are far out, back out otherwise.
func zoom_toward(ground: Vector2) -> void:
	if zoom_fraction() > 0.35:
		_target_distance = lerpf(min_distance, max_distance, 0.12)
		_target_focus = _clamp_focus(_target_focus.lerp(ground, 0.7))
	else:
		_target_distance = lerpf(min_distance, max_distance, 0.75)


func zoom_by(factor: float) -> void:
	_target_distance = clampf(_target_distance * factor, min_distance, max_distance)


func zoom_fraction() -> float:
	return inverse_lerp(min_distance, max_distance, _target_distance)


func _clamp_focus(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, bounds.position.x, bounds.end.x), clampf(p.y, bounds.position.y, bounds.end.y))


func _process(delta: float) -> void:
	if _glide.length_squared() > 4.0:
		pan_pixels(_glide * delta)
		_glide *= exp(-4.5 * delta)
	else:
		_glide = Vector2.ZERO
	var k := 1.0 - exp(-smoothing * delta)
	focus = focus.lerp(_target_focus, k)
	distance = lerpf(distance, _target_distance, k)
	yaw_deg = wrapf(yaw_deg + wrapf(_target_yaw - yaw_deg, -180.0, 180.0) * k, -180.0, 180.0)
	_apply()
	if _shake > 0.0:
		var s := Time.get_ticks_msec() * 0.001
		camera.h_offset = sin(s * 47.0) * _shake * 0.8 + sin(s * 31.0) * _shake * 0.4
		camera.v_offset = cos(s * 41.0) * _shake * 0.8
		_shake = maxf(_shake - _shake_decay * delta, 0.0)
		if _shake == 0.0:
			camera.h_offset = 0.0
			camera.v_offset = 0.0


## A short jolt (boss arrival): `strength` metres at the start, gone after `time` s.
## Scaled by distance so it reads the same at every zoom.
func shake(strength: float, time: float) -> void:
	_shake = strength * distance / 115.0
	_shake_decay = _shake / maxf(time, 0.05)


func _apply() -> void:
	var pitch := deg_to_rad(pitch_deg)
	var yaw := deg_to_rad(yaw_deg)
	var target := Vector3(focus.x, focus_height, focus.y)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.global_position = target + back * distance
	camera.look_at(target, Vector3.UP)
	if orthographic:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = distance * 0.55
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = fov_deg


func screen_ray(screen_pos: Vector2) -> Array:
	return [camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos)]
