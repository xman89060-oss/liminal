class_name SeedPad
extends Control
## 畫面上的數字鍵盤。網頁匯出沒有開啟虛擬鍵盤，手機無法用文字框輸入。

signal accepted(text: String)
signal cancelled

const MAX_DIGITS: int = 9
const KEY_SIZE: Vector2 = Vector2(112, 80)

var text: String = ""
var _display: Label
var _ok: Button


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var box: VBoxContainer = UiKit.column(self)
	_display = UiKit.label("", 48)
	box.add_child(_display)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	box.add_child(grid)
	for digit: int in range(1, 10):
		grid.add_child(UiKit.button(str(digit), type_digit.bind(str(digit)), KEY_SIZE))
	grid.add_child(UiKit.button("Clear", clear, KEY_SIZE))
	grid.add_child(UiKit.button("0", type_digit.bind("0"), KEY_SIZE))
	grid.add_child(UiKit.button("Del", delete_digit, KEY_SIZE))
	_ok = UiKit.button("OK", confirm)
	box.add_child(_ok)


func open(current: String) -> void:
	text = current
	_update()
	visible = true
	if is_inside_tree():
		_ok.grab_focus()


func type_digit(digit: String) -> void:
	if text.length() < MAX_DIGITS:
		text += digit
		_update()


func delete_digit() -> void:
	text = text.left(-1)
	_update()


func clear() -> void:
	text = ""
	_update()


func confirm() -> void:
	visible = false
	accepted.emit(text)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null or not key.pressed:
		return
	if key.unicode >= KEY_0 and key.unicode <= KEY_9:
		type_digit(char(key.unicode))
	elif key.keycode == KEY_BACKSPACE:
		delete_digit()
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		confirm()
	elif key.keycode == KEY_ESCAPE:
		visible = false
		cancelled.emit()
	else:
		return
	get_viewport().set_input_as_handled()


func _update() -> void:
	_display.text = "Seed: %s" % ("random" if text.is_empty() else text)
