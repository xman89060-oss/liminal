class_name MainMenu
extends Control
## 主選單。開始遊戲的實際行為由接收 start_requested 的一方決定。

signal start_requested(world_seed: int, resume: bool)

const SAVE_SCRIPT: String = "res://src/state/save_game.gd"
const MAX_SEED: int = 999999999

## 回傳存檔內容（空字典＝沒有存檔）。測試與示範可換掉。
var save_reader: Callable = _read_save

var seed_pad: SeedPad
var settings_panel: SettingsPanel
var seed_button: Button
var start_button: Button
var continue_button: Button

var _seed_text: String = ""
var _saved_seed: int = 0
var _main: Control


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	add_child(UiKit.backdrop(UiKit.BACKGROUND))
	_main = Control.new()
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_main)
	var box: VBoxContainer = UiKit.column(_main)
	box.add_child(UiKit.label("LIMINAL", 72))
	continue_button = UiKit.button("Continue", _on_continue)
	continue_button.visible = false
	box.add_child(continue_button)
	start_button = UiKit.button("New game", _on_start)
	box.add_child(start_button)
	seed_button = UiKit.button("", _on_seed)
	box.add_child(seed_button)
	box.add_child(UiKit.button("Settings", _on_settings))

	seed_pad = SeedPad.new()
	seed_pad.accepted.connect(_on_seed_accepted)
	seed_pad.cancelled.connect(_show_main)
	add_child(seed_pad)
	settings_panel = SettingsPanel.new()
	settings_panel.closed.connect(_show_main)
	add_child(settings_panel)
	_update_seed()


func _ready() -> void:
	settings_panel.settings.apply_volume()
	refresh()
	start_button.grab_focus()


## 重新檢查是否有存檔。
func refresh() -> void:
	var save: Dictionary = save_reader.call()
	continue_button.visible = not save.is_empty()
	_saved_seed = int(save.get("world_seed", 0))


## 空字串代表隨機。這裡只是挑種子，不屬於世界生成，可以用全域亂數。
static func seed_from(text: String) -> int:
	if text.is_empty():
		return randi_range(1, MAX_SEED)
	return text.to_int()


static func _read_save() -> Dictionary:
	# 存檔模組是另一個任務，尚未合併時視為沒有存檔
	if not ResourceLoader.exists(SAVE_SCRIPT):
		return {}
	return (load(SAVE_SCRIPT) as GDScript).call("read")


func _on_start() -> void:
	start_requested.emit(seed_from(_seed_text), false)


func _on_continue() -> void:
	start_requested.emit(_saved_seed, true)


func _on_seed() -> void:
	_main.visible = false
	seed_pad.open(_seed_text)


func _on_seed_accepted(text: String) -> void:
	_seed_text = text
	_update_seed()
	_show_main()


func _on_settings() -> void:
	_main.visible = false
	settings_panel.open()


func _show_main() -> void:
	_main.visible = true


func _update_seed() -> void:
	seed_button.text = "Seed: %s" % ("random" if _seed_text.is_empty() else _seed_text)
