extends Node
## 單獨查看選單用：開始後以一個空畫面代替遊戲。

const MENU: PackedScene = preload("res://src/ui/main_menu.tscn")
const PAUSE: PackedScene = preload("res://src/ui/pause_menu.tscn")

var _screen: Node


func _ready() -> void:
	_show_menu()


func _show_menu() -> void:
	var menu: MainMenu = MENU.instantiate()
	menu.start_requested.connect(_show_game)
	_replace(menu)


func _show_game(world_seed: int, resume: bool) -> void:
	var game: Node = Node.new()
	var label: Label = Label.new()
	label.text = "(game placeholder)  seed %d  resume %s" % [world_seed, resume]
	label.position = Vector2(16, 16)
	game.add_child(label)
	var pause: PauseMenu = PAUSE.instantiate()
	pause.set_world_seed(world_seed)
	pause.quit_requested.connect(_show_menu)
	game.add_child(pause)
	_replace(game)


func _replace(screen: Node) -> void:
	if _screen != null:
		_screen.queue_free()
	_screen = screen
	add_child(screen)
