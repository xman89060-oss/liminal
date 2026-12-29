extends Node
## 單獨查看結局畫面：按下按鈕後印出收到的訊號，再重播一次。

const ENDING: PackedScene = preload("res://src/ending/ending_screen.tscn")

var _ending: EndingScreen


func _ready() -> void:
	_play(12345)


func _play(world_seed: int) -> void:
	if _ending != null:
		_ending.queue_free()
	_ending = ENDING.instantiate()
	# 示範不可清掉玩家真正的存檔
	_ending.save_writer = func(_data: Dictionary) -> bool: return true
	_ending.set_world_seed(world_seed)
	_ending.restart_requested.connect(func(next_seed: int) -> void:
		print("restart_requested ", next_seed)
		_play(next_seed))
	_ending.quit_requested.connect(func() -> void:
		print("quit_requested")
		_play(world_seed))
	add_child(_ending)
