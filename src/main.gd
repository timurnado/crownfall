extends Node
## Root scene: swaps between the menu and a battle.

var _screen: Node


func _ready() -> void:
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
	if _screen:
		_screen.queue_free()
	_screen = next
	add_child(next)
