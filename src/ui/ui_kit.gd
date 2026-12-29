class_name UiKit
extends RefCounted
## 選單共用的樣式與元件。尺寸以短邊 720 的畫布為準，手機上按鈕高約 43 CSS px 以上。

const BUTTON_SIZE: Vector2 = Vector2(360, 80)
const FONT_SIZE: int = 32
const TEXT: Color = Color("#d8d2a8")
const BACKGROUND: Color = Color("#1c1a12")


static func theme() -> Theme:
	var result: Theme = Theme.new()
	result.default_font_size = FONT_SIZE
	var colors: Dictionary = {"normal": "#38341f", "hover": "#47422a", "pressed": "#5a5434"}
	for state: String in colors:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = Color(colors[state])
		box.set_corner_radius_all(6)
		result.set_stylebox(state, "Button", box)
	var focus: StyleBoxFlat = StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = TEXT
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(6)
	result.set_stylebox("focus", "Button", focus)
	for name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		result.set_color(name, "Button", TEXT)
	result.set_color("font_color", "Label", TEXT)
	# 預設軌道在深色底上幾乎看不見
	var tracks: Dictionary = {"slider": "#47422a", "grabber_area": "#8a845c", "grabber_area_highlight": "#a8a170"}
	for part: String in tracks:
		var track: StyleBoxFlat = StyleBoxFlat.new()
		track.bg_color = Color(tracks[part])
		track.content_margin_top = 5.0
		track.content_margin_bottom = 5.0
		result.set_stylebox(part, "HSlider", track)
	return result


static func button(text: String, action: Callable, size: Vector2 = BUTTON_SIZE) -> Button:
	var result: Button = Button.new()
	result.text = text
	result.custom_minimum_size = size
	result.pressed.connect(action)
	return result


static func label(text: String, font_size: int = FONT_SIZE) -> Label:
	var result: Label = Label.new()
	result.text = text
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.add_theme_font_size_override("font_size", font_size)
	return result


static func backdrop(color: Color) -> ColorRect:
	var result: ColorRect = ColorRect.new()
	result.color = color
	result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return result


## 在 parent 中央放一個直欄。
static func column(parent: Control) -> VBoxContainer:
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var result: VBoxContainer = VBoxContainer.new()
	result.add_theme_constant_override("separation", 16)
	center.add_child(result)
	return result
