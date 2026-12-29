class_name EndingScreen
extends CanvasLayer
## 走進真正出口後的結局畫面：先是和一般通道一樣的黑屏，接著慢慢亮起戶外的黃昏，最後出現按鈕。
## 接收端要先卸載遊戲世界再加入本節點：加入時會清掉存檔，世界若還在，自動存檔會寫回去。
## 環境聲隨世界一起消失，結局刻意保持安靜。

signal restart_requested(world_seed: int)
signal quit_requested

const BLACK_SECONDS: float = 2.0
const REVEAL_SECONDS: float = 5.0
const BUTTONS_AT: float = 6.0
const BUTTONS_FADE_SECONDS: float = 1.0

## 寫入空字典＝沒有存檔，主選單就不會出現 Continue。測試與示範可換掉。
var save_writer: Callable = SaveGame.write

var restart_button: Button
var menu_button: Button

var _curtain: ColorRect
var _buttons: VBoxContainer
var _seed_label: Label
var _elapsed: float = 0.0
var _chosen: bool = false


func _init() -> void:
	layer = 20
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UiKit.theme()
	add_child(root)
	var view: EndingView = EndingView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(view)
	_curtain = UiKit.backdrop(Color.BLACK)
	root.add_child(_curtain)

	# 按鈕放在天空的部分，不擋住地平線
	var sky: Control = Control.new()
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.anchor_bottom = EndingView.HORIZON
	root.add_child(sky)
	_buttons = UiKit.column(sky)
	_seed_label = UiKit.label("")
	_buttons.add_child(_seed_label)
	restart_button = UiKit.button("New game", _on_restart)
	_buttons.add_child(restart_button)
	menu_button = UiKit.button("Main menu", _on_menu)
	_buttons.add_child(menu_button)
	advance(0.0)


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	save_writer.call({})


func _process(delta: float) -> void:
	advance(delta)


## 顯示剛逃出的那個種子。
func set_world_seed(world_seed: int) -> void:
	_seed_label.text = "Seed: %d" % world_seed


## 推進演出。按鈕出現前是隱藏的，避免還按著鍵或手指時誤觸。
func advance(seconds: float) -> void:
	_elapsed += seconds
	_curtain.color.a = 1.0 - smoothstep(BLACK_SECONDS, BLACK_SECONDS + REVEAL_SECONDS, _elapsed)
	var shown: bool = _elapsed >= BUTTONS_AT
	_buttons.modulate.a = clampf((_elapsed - BUTTONS_AT) / BUTTONS_FADE_SECONDS, 0.0, 1.0)
	if shown != _buttons.visible:
		_buttons.visible = shown
		if shown and restart_button.is_inside_tree():
			restart_button.grab_focus()


func buttons_shown() -> bool:
	return _buttons.visible


## 黑幕的不透明度，1 為全黑。
func curtain_alpha() -> float:
	return _curtain.color.a


func _on_restart() -> void:
	if _choose():
		restart_requested.emit(MainMenu.seed_from(""))


func _on_menu() -> void:
	if _choose():
		quit_requested.emit()


## 接收端要到下一影格才移除本節點，所以只接受第一次點擊。
func _choose() -> bool:
	if _chosen:
		return false
	_chosen = true
	return true
