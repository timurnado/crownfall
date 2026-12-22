extends Node
## Root scene: swaps between the menu and a battle.

var _screen: Node
## Covers the swap between screens: building a battle takes a moment, so it
## happens behind the dark and the new screen fades in once it is ready.
var _cover: ColorRect
var _swapping := false


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_cover = ColorRect.new()
	_cover.color = Color(0.03, 0.035, 0.045)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_cover)
	show_menu("title")


func show_menu(page := "levels") -> void:
	var menu := MenuScreen.new(page)
	menu.level_chosen.connect(start_battle)
	menu.daily_chosen.connect(start_daily)
	_swap(menu)


func start_battle(level_id: String) -> void:
	Game.current_level = level_id
	var battle := Battle.new(level_id)
	battle.finished.connect(func(): show_menu("levels"))
	_swap(battle)


## The daily challenge: a won level under today's modifier (DailyChallenge).
func start_daily(challenge: Dictionary) -> void:
	var battle := Battle.new(challenge.level, challenge)
	battle.finished.connect(func(): show_menu("levels"))
	_swap(battle)


func _swap(next: Node) -> void:
	if _swapping:
		next.free()  # a second tap while the first is on its way
		return
	_swapping = true
	if _screen:
		_cover.mouse_filter = Control.MOUSE_FILTER_STOP
		_cover.visible = true
		await _fade_cover(1.0, 0.12).finished
		_screen.queue_free()
	_screen = next
	add_child(next)
	# the first frames (pipeline warm-up in a battle) stay behind the cover
	for i in Battle.WARM_FRAMES + 2:
		await get_tree().process_frame
	_swapping = false
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_cover(0.0, 0.3).tween_callback(_cover.hide)


var _cover_tween: Tween

func _fade_cover(alpha: float, time: float) -> Tween:
	if _cover_tween:
		_cover_tween.kill()  # a swap that starts while the last one still fades in
	_cover_tween = create_tween()
	_cover_tween.tween_property(_cover, "modulate:a", alpha, time)
	return _cover_tween
