extends RefCounted
## 選單測試：節點不進場景樹，直接呼叫方法與按鈕訊號。

const MENU: PackedScene = preload("res://src/ui/main_menu.tscn")
const PAUSE: PackedScene = preload("res://src/ui/pause_menu.tscn")
const TEMP: String = "user://test_settings.cfg"


func _menu(save: Dictionary, got: Array) -> MainMenu:
	var menu: MainMenu = MENU.instantiate()
	menu.save_reader = func() -> Dictionary: return save
	menu.refresh()
	menu.start_requested.connect(func(world_seed: int, resume: bool) -> void: got.append([world_seed, resume]))
	return menu


func test_typed_seed_is_used_for_new_game() -> String:
	var got: Array = []
	var menu: MainMenu = _menu({}, got)
	menu.seed_button.pressed.emit()
	for digit: String in "1234567890123":
		menu.seed_pad.type_digit(digit)
	menu.seed_pad.delete_digit()
	menu.seed_pad.confirm()
	menu.start_button.pressed.emit()
	menu.free()
	return "" if got == [[12345678, false]] else "得到 %s" % str(got)


func test_blank_seed_is_random_and_positive() -> String:
	for i: int in 50:
		var value: int = MainMenu.seed_from("")
		if value < 1 or value > MainMenu.MAX_SEED:
			return "種子超出範圍：%d" % value
	return ""


func test_continue_only_with_save() -> String:
	var got: Array = []
	var empty: MainMenu = _menu({}, got)
	var shown_without_save: bool = empty.continue_button.visible
	empty.free()
	var menu: MainMenu = _menu({"world_seed": 77}, got)
	var shown: bool = menu.continue_button.visible
	menu.continue_button.pressed.emit()
	menu.free()
	if shown_without_save or not shown:
		return "Continue 的顯示狀態錯誤"
	return "" if got == [[77, true]] else "得到 %s" % str(got)


## 不換掉 save_reader，確認預設真的讀得到 SaveGame 寫的檔。
func test_default_reader_reads_save_game() -> String:
	var original: String = SaveGame.path
	SaveGame.path = "user://test_ui_save.dat"
	SaveGame.write({"world_seed": 9})
	var menu: MainMenu = MENU.instantiate()
	menu.refresh()
	var shown: bool = menu.continue_button.visible
	menu.free()
	DirAccess.remove_absolute(SaveGame.path)
	SaveGame.path = original
	return "" if shown else "有存檔卻沒有 Continue"


func test_settings_round_trip_and_clamp() -> String:
	var settings: UserSettings = UserSettings.new()
	settings.volume = 0.25
	settings.look_sensitivity = 99.0
	if not settings.save_to(TEMP):
		return "寫入失敗"
	var loaded: UserSettings = UserSettings.load_from(TEMP)
	DirAccess.remove_absolute(TEMP)
	if not is_equal_approx(loaded.volume, 0.25) or not is_equal_approx(loaded.look_sensitivity, UserSettings.MAX_SENSITIVITY):
		return "讀回 %f %f" % [loaded.volume, loaded.look_sensitivity]
	return ""


func test_settings_panel_applies_and_saves() -> String:
	var panel: SettingsPanel = SettingsPanel.new()
	panel.settings = UserSettings.new()
	panel.path = TEMP
	panel.open()
	var bus_before: float = AudioServer.get_bus_volume_db(0)
	panel.volume_slider.value_changed.emit(0.5)  # 不在場景樹時 Range 不會自己發訊號
	var applied: float = db_to_linear(AudioServer.get_bus_volume_db(0))
	AudioServer.set_bus_volume_db(0, bus_before)
	panel.close()
	panel.free()
	var saved: float = UserSettings.load_from(TEMP).volume
	DirAccess.remove_absolute(TEMP)
	if not is_equal_approx(applied, 0.5) or not is_equal_approx(saved, 0.5):
		return "套用 %f，存檔 %f" % [applied, saved]
	return ""


func test_pause_open_close_and_quit() -> String:
	var pause: PauseMenu = PAUSE.instantiate()
	var events: Array[String] = []
	pause.opened.connect(func() -> void: events.append("opened"))
	pause.closed.connect(func() -> void: events.append("closed"))
	pause.quit_requested.connect(func() -> void: events.append("quit"))
	pause.pause_button.pressed.emit()
	pause.open()
	pause.close()
	pause.open()
	pause.quit()
	var still_open: bool = pause.is_open
	pause.free()
	if still_open or events != ["opened", "closed", "opened", "quit"]:
		return "事件順序錯誤：%s" % str(events)
	return ""


## Player 收到 Esc 時會先放開滑鼠；選單仍要記得原本是鎖定的，關閉後才能還原。
func test_pause_remembers_capture_released_by_player() -> String:
	var pause: PauseMenu = PAUSE.instantiate()
	pause._was_captured = true
	pause.open()
	var recapture: bool = pause._recapture
	pause.free()
	return "" if recapture else "忘了原本的滑鼠鎖定"
