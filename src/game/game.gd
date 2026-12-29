extends Node
## 主場景：在主選單與遊戲世界之間切換。

const MENU: PackedScene = preload("res://src/ui/main_menu.tscn")

var menu: MainMenu
var world: GameWorld


func _ready() -> void:
	_show_menu()


func start(world_seed: int, resume: bool) -> void:
	var save: Dictionary = SaveGame.read() if resume else {}
	if menu != null:
		menu.queue_free()
		menu = null
	world = GameWorld.new()
	world.quit_requested.connect(_show_menu)
	add_child(world)
	world.start(world_seed, save)


func _show_menu() -> void:
	if world != null:
		world.queue_free()
		world = null
	menu = MENU.instantiate()
	menu.start_requested.connect(start)
	add_child(menu)
