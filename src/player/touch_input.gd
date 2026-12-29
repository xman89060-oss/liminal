class_name TouchInput
extends RefCounted
## 多指觸控狀態：左半邊是浮動搖桿，右半邊拖曳轉視角。

const RADIUS: float = 90.0
const DEADZONE: float = 0.15
## 拇指推出圓圈到這個倍數就改為快走，不必另外放按鈕。
const RUN_RATIO: float = 1.5

var stick_finger: int = -1
var look_finger: int = -1
var origin: Vector2 = Vector2.ZERO
var knob: Vector2 = Vector2.ZERO


func press(finger: int, position: Vector2, screen_width: float) -> void:
	release(finger)
	if position.x < screen_width / 2.0:
		if stick_finger == -1:
			stick_finger = finger
			origin = position
			knob = position
	elif look_finger == -1:
		look_finger = finger


## 回傳這次拖曳要轉動視角的位移。
func drag(finger: int, position: Vector2, relative: Vector2) -> Vector2:
	if finger == stick_finger:
		knob = position
	elif finger == look_finger:
		return relative
	return Vector2.ZERO


func release(finger: int) -> void:
	if finger == stick_finger:
		stick_finger = -1
	if finger == look_finger:
		look_finger = -1


func reset() -> void:
	stick_finger = -1
	look_finger = -1


func is_stick_active() -> bool:
	return stick_finger != -1


func move_vector() -> Vector2:
	if not is_stick_active():
		return Vector2.ZERO
	var offset: Vector2 = (knob - origin) / RADIUS
	if offset.length() < DEADZONE:
		return Vector2.ZERO
	return offset.limit_length(1.0)


func is_running() -> bool:
	return is_stick_active() and (knob - origin).length() >= RADIUS * RUN_RATIO
