extends Node
## 主場景：在主選單、遊戲世界與結局畫面之間切換。

const MENU: PackedScene = preload("res://src/ui/main_menu.tscn")
const ENDING: PackedScene = preload("res://src/ending/ending_screen.tscn")

var menu: MainMenu
var world: GameWorld
var ending: EndingScreen


func _ready() -> void:
	_show_menu()


func start(world_seed: int, resume: bool) -> void:
	var save: Dictionary = SaveGame.read() if resume else {}
	_clear()
	world = GameWorld.new()
	world.quit_requested.connect(_show_menu)
	world.escaped.connect(_show_ending, CONNECT_DEFERRED)
	add_child(world)
	world.start(world_seed, save)


func _show_menu() -> void:
	_clear()
	menu = MENU.instantiate()
	menu.start_requested.connect(start)
	add_child(menu)


## 結局畫面加入時會清掉存檔；逃脫後的世界不會再寫入。
func _show_ending(world_seed: int) -> void:
	_clear()
	ending = ENDING.instantiate()
	ending.set_world_seed(world_seed)
	ending.restart_requested.connect(start.bind(false))
	ending.quit_requested.connect(_show_menu)
	add_child(ending)


func _clear() -> void:
	for screen: Node in [menu, world, ending]:
		if screen != null:
			screen.queue_free()
	menu = null
	world = null
	ending = null
