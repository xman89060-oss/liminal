class_name PlayerMotion
extends RefCounted
## 玩家移動與視角的純計算。

const WALK_SPEED: float = 3.0
const RUN_SPEED: float = 5.0
const WATER_SLOWDOWN: float = 0.45
const MIN_WATER_FACTOR: float = 0.45
const PITCH_LIMIT: float = deg_to_rad(85.0)
const STRIDE: float = 1.5
const WADE_DEPTH: float = 0.05
const BASE_FOV: float = 65.0
const MIN_HORIZONTAL_FOV: float = 60.0
## 手機橫向很寬，水平視角太大會讓近處的牆暴漲、遠處縮小，比例失真
const MAX_HORIZONTAL_FOV: float = 100.0
const MAX_VERTICAL_FOV: float = 90.0


static func speed(running: bool, water_depth: float) -> float:
	var factor: float = maxf(1.0 - maxf(water_depth, 0.0) * WATER_SLOWDOWN, MIN_WATER_FACTOR)
	return (RUN_SPEED if running else WALK_SPEED) * factor


## input 的 x 向右為正、y 向後為正（與 Input.get_vector 一致）。
static func velocity(input: Vector2, yaw: float, running: bool, water_depth: float) -> Vector3:
	var limited: Vector2 = input.limit_length(1.0)
	return Vector3(limited.x, 0.0, limited.y).rotated(Vector3.UP, yaw) * speed(running, water_depth)


static func pitch(current: float, delta: float) -> float:
	return clampf(current + delta, -PITCH_LIMIT, PITCH_LIMIT)


## wade 是泡在裡面時的名稱（水或球池）。
static func surface(water_depth: float, wade: String = "water") -> String:
	return wade if water_depth > WADE_DEPTH else "floor"


## 直向手機若沿用固定的垂直視角，左右會窄到像在看門縫；太寬的畫面則限制水平視角。
static func vertical_fov(aspect: float) -> float:
	var narrow: float = _vertical_for(MIN_HORIZONTAL_FOV, aspect)
	var wide: float = _vertical_for(MAX_HORIZONTAL_FOV, aspect)
	return minf(maxf(narrow, minf(BASE_FOV, wide)), MAX_VERTICAL_FOV)


## 在這個長寬比下，水平視角剛好是 horizontal 度時的垂直視角。
static func _vertical_for(horizontal: float, aspect: float) -> float:
	return rad_to_deg(atan(tan(deg_to_rad(horizontal) / 2.0) / maxf(aspect, 0.01))) * 2.0
