class_name SettingsPanel
extends Control
## 主選單與暫停選單共用的設定畫面；關閉時寫入檔案。

signal changed(settings: UserSettings)
signal closed

var settings: UserSettings = UserSettings.shared()
var path: String = UserSettings.PATH

var volume_slider: HSlider
var sensitivity_slider: HSlider
var _volume_label: Label
var _sensitivity_label: Label


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var box: VBoxContainer = UiKit.column(self)
	box.add_child(UiKit.label("Settings", 48))
	_volume_label = UiKit.label("")
	box.add_child(_volume_label)
	volume_slider = _slider(box, 0.0, 1.0, 0.05)
	_sensitivity_label = UiKit.label("")
	box.add_child(_sensitivity_label)
	sensitivity_slider = _slider(box, UserSettings.MIN_SENSITIVITY, UserSettings.MAX_SENSITIVITY, 0.1)
	box.add_child(UiKit.button("Back", close))
	volume_slider.value_changed.connect(_on_volume)
	sensitivity_slider.value_changed.connect(_on_sensitivity)


func open() -> void:
	volume_slider.set_value_no_signal(settings.volume)
	sensitivity_slider.set_value_no_signal(settings.look_sensitivity)
	_update_labels()
	visible = true


func close() -> void:
	if not visible:
		return
	settings.save_to(path)
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _on_volume(value: float) -> void:
	settings.volume = value
	settings.apply_volume()
	_update_labels()
	changed.emit(settings)


func _on_sensitivity(value: float) -> void:
	settings.look_sensitivity = value
	_update_labels()
	changed.emit(settings)


func _update_labels() -> void:
	_volume_label.text = "Volume  %d%%" % roundi(settings.volume * 100.0)
	_sensitivity_label.text = "Look sensitivity  %.1fx" % settings.look_sensitivity


func _slider(parent: Container, from: float, to: float, step: float) -> HSlider:
	var result: HSlider = HSlider.new()
	result.min_value = from
	result.max_value = to
	result.step = step
	result.custom_minimum_size = Vector2(UiKit.BUTTON_SIZE.x, 64)
	parent.add_child(result)
	return result
