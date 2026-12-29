class_name EndingView
extends Control
## 結局的畫面：黃昏、筆直的路、電線桿、一盞路燈，沒有人。全部用程式繪製。

const HORIZON: float = 0.68
const SKY_STOPS: Array[float] = [0.0, 0.62, 1.0]
const SKY_COLORS: Array[Color] = [Color("#39445a"), Color("#77788a"), Color("#d6bd96")]
const GROUND_FAR: Color = Color("#2b2925")
const GROUND_NEAR: Color = Color("#121110")
const ROAD: Color = Color("#3a3731")
const ROAD_LINE: Color = Color("#8d8567")
const SILHOUETTE: Color = Color("#17161a")
const LAMP: Color = Color("#f2d99a")
const POLES: int = 7


func _draw() -> void:
	var horizon: float = size.y * HORIZON
	for i: int in SKY_STOPS.size() - 1:
		_band(horizon * SKY_STOPS[i], horizon * SKY_STOPS[i + 1], SKY_COLORS[i], SKY_COLORS[i + 1])
	_band(horizon, size.y, GROUND_FAR, GROUND_NEAR)
	_draw_road(horizon)
	_draw_poles(horizon)
	_draw_lamp(horizon)


## 地面上的點：side 是相對畫面寬度的左右偏移，depth 1 為最近、越大越遠。
func _ground(side: float, depth: float, horizon: float) -> Vector2:
	return Vector2(size.x * (0.5 + side / depth), horizon + (size.y - horizon) / depth)


func _draw_road(horizon: float) -> void:
	var vanishing: Vector2 = Vector2(size.x * 0.5, horizon)
	draw_colored_polygon(PackedVector2Array([vanishing, _ground(0.4, 1.0, horizon), _ground(-0.4, 1.0, horizon)]), ROAD)
	var depth: float = 1.05
	while depth < 14.0:
		var far: float = depth * 1.18
		draw_colored_polygon(PackedVector2Array([_ground(-0.008, depth, horizon), _ground(0.008, depth, horizon), _ground(0.008, far, horizon), _ground(-0.008, far, horizon)]), ROAD_LINE)
		depth = far * 1.22


func _draw_poles(horizon: float) -> void:
	var height: float = size.y * 0.5
	var arm: float = minf(size.x, size.y) * 0.05
	var previous: PackedVector2Array = []
	for i: int in POLES:
		var depth: float = 1.15 + i * i * 0.28 + i * 0.5
		var foot: Vector2 = _ground(0.44, depth, horizon)
		var top: Vector2 = Vector2(foot.x, horizon - height / depth)
		draw_line(foot, top, SILHOUETTE, maxf(10.0 / depth, 1.0), true)
		var ends: PackedVector2Array = [top + Vector2(-arm, arm * 0.3) / depth, top + Vector2(arm, arm * 0.3) / depth]
		draw_line(ends[0], ends[1], SILHOUETTE, maxf(5.0 / depth, 1.0), true)
		for side: int in previous.size():
			_draw_wire(previous[side], ends[side], size.y * 0.02 / depth)
		previous = ends


func _draw_wire(from: Vector2, to: Vector2, sag: float) -> void:
	var points: PackedVector2Array = []
	for i: int in 9:
		var t: float = i / 8.0
		points.append(from.lerp(to, t) + Vector2(0.0, sag * 4.0 * t * (1.0 - t)))
	draw_polyline(points, SILHOUETTE, 1.0, true)


func _draw_lamp(horizon: float) -> void:
	var depth: float = 2.2
	var foot: Vector2 = _ground(-0.62, depth, horizon)
	var top: Vector2 = Vector2(foot.x, horizon - size.y * 0.3 / depth)
	var head: Vector2 = top + Vector2(minf(size.x, size.y) * 0.035, 0.0)
	draw_line(foot, top, SILHOUETTE, 5.0, true)
	draw_line(top, head, SILHOUETTE, 4.0, true)
	for i: int in range(6, 0, -1):
		draw_circle(head, i * 5.0, Color(LAMP, 0.05))
	draw_circle(head, 4.0, LAMP)


func _band(top: float, bottom: float, top_color: Color, bottom_color: Color) -> void:
	var points: PackedVector2Array = [Vector2(0, top), Vector2(size.x, top), Vector2(size.x, bottom), Vector2(0, bottom)]
	draw_polygon(points, PackedColorArray([top_color, top_color, bottom_color, bottom_color]))
