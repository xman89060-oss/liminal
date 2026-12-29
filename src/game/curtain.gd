class_name Curtain
extends CanvasLayer
## 載入與切換世界時的黑幕。

## 蓋住除錯面板（5）與觸控圖示，但仍在暫停選單（10）之下
const LAYER: int = 9

var _rect: ColorRect = ColorRect.new()
var _target: float = 1.0
var _speed: float = 0.0


func _init() -> void:
	layer = LAYER
	_rect.color = Color.BLACK
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 不可攔截輸入，否則黑幕期間放開手指的事件會遺失，搖桿會卡住
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)


## seconds 為 0 時立刻套用。
func fade_to(target: float, seconds: float) -> void:
	_target = target
	if seconds <= 0.0:
		_apply(target)
		return
	_speed = absf(target - _rect.color.a) / seconds


func advance(delta: float) -> void:
	if _rect.color.a != _target:
		_apply(move_toward(_rect.color.a, _target, _speed * delta))


func alpha() -> float:
	return _rect.color.a


func _apply(value: float) -> void:
	_rect.color.a = value
	_rect.visible = value > 0.0
