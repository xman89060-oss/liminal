class_name ChunkSpace
extends RefCounted
## 一個 chunk 裡可站立的空間：檢查位置、挑落點與面向。座標一律是樓層座標。純資料。

const PLAYER_RADIUS: float = 0.3
## 出生時周圍多留一點空間，才不會一睜眼就貼著牆
const SPAWN_MARGIN: float = 0.6
## 高於玩家頭頂的門楣不算阻擋
const HEAD: float = 1.75
## 貼地的薄片不算阻擋
const SILL: float = 0.05
const SIGHT_STEP: float = 0.25
const RoomFixtures: GDScript = preload("res://src/build3d/room_fixtures.gd")
## 依 yaw 0、90、180、270 度時的前方
const FACINGS: Array[Vector3] = [Vector3.FORWARD, Vector3.LEFT, Vector3.BACK, Vector3.RIGHT]

var side: float
## chunk 西北角的地面
var origin: Vector3

var _cell: float
var _boxes: Array[AABB] = []
## 階梯、滑梯等固定物的佔地；上面可能站得了人
var _fixtures: Array[AABB] = []
## 通道房間（cell 座標）。落點避開它，才不會一抵達就又被帶走。
var _passage: Rect2i = Rect2i()


func _init(plan: ChunkPlan, level: Dictionary) -> void:
	_cell = level["cell_size"]
	side = MapGenerator.SIZE * _cell
	origin = Vector3(plan.coord.x, 0, plan.coord.y) * side
	for box: WallBoxes.Box in WallBoxes.walls(plan, level) + WallBoxes.obstacles(plan, level):
		_boxes.append(box.aabb)
		if box.surface == RoomFixtures.FOOTPRINT:
			_fixtures.append(box.aabb)
	_boxes.append_array(PropBuilder.collect(plan, level).solids)
	if plan.passage_room >= 0:
		_passage = plan.rooms[plan.passage_room].rect


static func chunk_at(position: Vector3, level: Dictionary) -> Vector2i:
	var size: float = MapGenerator.SIZE * float(level["cell_size"])
	return Vector2i(floori(position.x / size), floori(position.z / size))


## 以腳底位置判斷：在這個 chunk 內、站在地面上，且離所有牆與家具至少 margin。
func is_clear(feet: Vector3, margin: float) -> bool:
	var local: Vector3 = feet - origin
	if local.x < 0.0 or local.z < 0.0 or local.x > side or local.z > side:
		return false
	if absf(local.y) > 0.5:
		return false
	var point: Vector2 = Vector2(local.x, local.z)
	for box: AABB in _boxes:
		if box.position.y >= HEAD or box.end.y <= SILL:
			continue
		var low: Vector2 = Vector2(box.position.x, box.position.z)
		var high: Vector2 = Vector2(box.end.x, box.end.z)
		if point.distance_to(point.clamp(low, high)) < margin:
			return false
	return true


## 腳底高於地面、又在某個固定物的範圍內。離地的位置只可能是走上去之後存下的。
func is_on_fixture(feet: Vector3) -> bool:
	var local: Vector3 = feet - origin
	if local.y <= SILL:
		return false
	for box: AABB in _fixtures:
		var inside: bool = local.x >= box.position.x and local.x <= box.end.x and local.z >= box.position.z and local.z <= box.end.z
		if inside and local.y <= box.end.y + SILL:
			return true
	return false


## 最靠近 chunk 中央、可以站人的 cell 中心。
func spawn_position() -> Vector3:
	var cells: Array[Vector2i] = []
	for z: int in MapGenerator.SIZE:
		for x: int in MapGenerator.SIZE:
			if not _passage.has_point(Vector2i(x, z)):
				cells.append(Vector2i(x, z))
	var center: Vector2 = Vector2.ONE * (MapGenerator.SIZE - 1) / 2.0
	# 距離相同時用座標排序，結果才固定
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: float = center.distance_squared_to(Vector2(a))
		var db: float = center.distance_squared_to(Vector2(b))
		return a < b if is_equal_approx(da, db) else da < db)
	for margin: float in [SPAWN_MARGIN, PLAYER_RADIUS]:
		for cell: Vector2i in cells:
			var feet: Vector3 = origin + Vector3((cell.x + 0.5) * _cell, 0, (cell.y + 0.5) * _cell)
			if is_clear(feet, margin):
				return feet
	return origin + Vector3(side / 2.0, 0, side / 2.0)


## 面向看得最遠的方向，避免一開始就對著牆。
func open_yaw(feet: Vector3) -> float:
	var best: int = 0
	var farthest: int = -1
	for i: int in FACINGS.size():
		var steps: int = 0
		while is_clear(feet + FACINGS[i] * (steps + 1) * SIGHT_STEP, PLAYER_RADIUS):
			steps += 1
		if steps > farthest:
			farthest = steps
			best = i
	return best * PI / 2.0
