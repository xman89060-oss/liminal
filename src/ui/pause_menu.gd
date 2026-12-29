class_name PauseMenu
extends CanvasLayer
## 遊戲中的暫停鈕與暫停畫面。
## 不暫停場景樹（之後要連線）；由接收 opened / closed 的一方停用玩家輸入。

signal opened
signal closed
signal quit_requested

## 瀏覽器可能在解除滑鼠鎖定後又送出 Esc，這段時間內忽略，避免選單立刻關掉。
const UNLOCK_GRACE_MSEC: int = 300

var is_open: bool = false
var settings_panel: SettingsPanel
var pause_button: Button

var _overlay: Control
var _main: Control
var _seed_label: Label
var _resume: Button
var _was_captured: bool = false
var _recapture: bool = false
var _unlocked_at: int = -UNLOCK_GRACE_MSEC


func _init() -> void:
	layer = 10
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	add_child(root)

	pause_button = UiKit.button("II", open, Vector2(80, 80))
	pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.modulate.a = 0.6
	root.add_child(pause_button)

	_overlay = UiKit.backdrop(Color(UiKit.BACKGROUND, 0.85))
	_overlay.visible = false
	root.add_child(_overlay)
	_main = Control.new()
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(_main)
	var box: VBoxContainer = UiKit.column(_main)
	box.add_child(UiKit.label("Paused", 48))
	_seed_label = UiKit.label("")
	box.add_child(_seed_label)
	_resume = UiKit.button("Resume", close)
	box.add_child(_resume)
	box.add_child(UiKit.button("Settings", _on_settings))
	box.add_child(UiKit.button("Main menu", quit))

	settings_panel = SettingsPanel.new()
	settings_panel.closed.connect(func() -> void: _main.visible = true)
	_overlay.add_child(settings_panel)


## 顯示目前種子，方便玩家記下或分享。
func set_world_seed(world_seed: int) -> void:
	_seed_label.text = "Seed: %d" % world_seed


func open() -> void:
	if is_open:
		return
	is_open = true
	# Player 可能在同一個 Esc 事件先放開滑鼠，所以也看上一影格的狀態
	_recapture = _was_captured or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show(true)
	opened.emit()


func close() -> void:
	if not is_open:
		return
	settings_panel.close()
	is_open = false
	_show(false)
	if _recapture:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


## 回主選單：不恢復滑鼠鎖定，也不發出 closed。
func quit() -> void:
	settings_panel.close()
	is_open = false
	_show(false)
	quit_requested.emit()


func _process(_delta: float) -> void:
	# 網頁上按 Esc 只會解除滑鼠鎖定，遊戲收不到按鍵，所以改看鎖定狀態
	var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _was_captured and not captured and not is_open:
		open()
		_unlocked_at = Time.get_ticks_msec()
	_was_captured = captured


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	var p_key: bool = key != null and key.pressed and not key.echo and key.keycode == KEY_P
	if not p_key and not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if not is_open:
		open()
	elif Time.get_ticks_msec() - _unlocked_at >= UNLOCK_GRACE_MSEC:
		close()


func _show(on: bool) -> void:
	_overlay.visible = on
	_main.visible = true
	pause_button.visible = not on
	if on and _resume.is_inside_tree():
		_resume.grab_focus()


func _on_settings() -> void:
	_main.visible = false
	settings_panel.open()
