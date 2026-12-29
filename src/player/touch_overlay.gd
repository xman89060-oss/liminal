extends Control
## 畫出虛擬搖桿。只負責顯示，不吃任何輸入。

const RING: Color = Color(1.0, 1.0, 1.0, 0.25)
const KNOB: Color = Color(1.0, 1.0, 1.0, 0.35)
const KNOB_RUNNING: Color = Color(1.0, 1.0, 1.0, 0.6)
const KNOB_RADIUS: float = 32.0

var touch: TouchInput


func _draw() -> void:
	if touch == null or not touch.is_stick_active():
		return
	draw_arc(touch.origin, TouchInput.RADIUS, 0.0, TAU, 48, RING, 3.0, true)
	var offset: Vector2 = (touch.knob - touch.origin).limit_length(TouchInput.RADIUS * TouchInput.RUN_RATIO)
	draw_circle(touch.origin + offset, KNOB_RADIUS, KNOB_RUNNING if touch.is_running() else KNOB)
