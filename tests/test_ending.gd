extends RefCounted
## 結局畫面測試：節點不進場景樹，直接呼叫方法與按鈕訊號。

const ENDING: PackedScene = preload("res://src/ending/ending_screen.tscn")


func test_starts_black_and_buttons_wait_for_reveal() -> String:
	var ending: EndingScreen = ENDING.instantiate()
	var black: bool = is_equal_approx(ending.curtain_alpha(), 1.0) and not ending.buttons_shown()
	ending.advance(EndingScreen.BUTTONS_AT - 0.1)
	var early: bool = ending.buttons_shown()
	ending.advance(EndingScreen.REVEAL_SECONDS)
	var done: bool = is_zero_approx(ending.curtain_alpha()) and ending.buttons_shown()
	ending.free()
	if not black or early or not done:
		return "演出順序錯誤：black=%s early=%s done=%s" % [black, early, done]
	return ""


## 用預設的 save_writer，確認逃出後存檔真的讀不到了。
func test_entering_the_ending_clears_the_save() -> String:
	var original: String = SaveGame.path
	SaveGame.path = "user://test_ending_save.dat"
	SaveGame.write({"world_seed": 3})
	var ending: EndingScreen = ENDING.instantiate()
	ending._ready()
	var left: Dictionary = SaveGame.read()
	ending.free()
	DirAccess.remove_absolute(SaveGame.path)
	SaveGame.path = original
	return "" if left.is_empty() else "存檔還在：%s" % left


func test_restart_emits_one_new_seed() -> String:
	var ending: EndingScreen = ENDING.instantiate()
	var seeds: Array[int] = []
	var quits: Array[bool] = []
	ending.restart_requested.connect(func(world_seed: int) -> void: seeds.append(world_seed))
	ending.quit_requested.connect(func() -> void: quits.append(true))
	ending.restart_button.pressed.emit()
	ending.restart_button.pressed.emit()
	ending.menu_button.pressed.emit()
	ending.free()
	if seeds.size() != 1 or seeds[0] < 1 or seeds[0] > MainMenu.MAX_SEED or not quits.is_empty():
		return "得到 %s %s" % [seeds, quits]
	return ""


func test_main_menu_button_emits_quit() -> String:
	var ending: EndingScreen = ENDING.instantiate()
	var quits: Array[bool] = []
	ending.quit_requested.connect(func() -> void: quits.append(true))
	ending.menu_button.pressed.emit()
	ending.free()
	return "" if quits.size() == 1 else "得到 %s" % str(quits)
