class_name ChunkSpace
extends RefCounted
## 單一 chunk 的可站立空間：出生點、面向，以及封住邊界開口的外牆。純資料。

const PLAYER_RADIUS: float = 0.3
## 出生時周圍多留一點空間，才不會一睜眼就貼著牆
const SPAWN_MARGIN: float = 0.6
## 高於玩家頭頂的門楣不算阻擋
const HEAD: float = 1.75
const SEAL: float = 0.2
const SIGHT_STEP: float = 0.25
## 依 yaw 0、90、180、270 度時的前方
const FACINGS: Array[Vector3] = [Vector3.FORWARD, Vector3.LEFT, Vector3.BACK, Vector3.RIGHT]

var side: float

var _cell: float
var _height: float = 0.0
var _boxes: Array[WallBoxes.Box]


func _init(plan: ChunkPlan, level: Dictionary) -> void:
	_cell = level["cell_size"]
	side = MapGenerator.SIZE * _cell
	_boxes = WallBoxes.walls(plan, level)
	_boxes.append_array(WallBoxes.obstacles(plan, level))
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		_height = maxf(_height, WallBoxes.room_height(room, level))


## 貼在 chunk 外側的四面牆。只建一個 chunk 時，邊界開口外面是虛空。
func seal_boxes() -> Array[AABB]:
	var length: float = side + SEAL * 2.0
	return [
		AABB(Vector3(-SEAL, 0, -SEAL), Vector3(length, _height, SEAL)),
		AABB(Vector3(-SEAL, 0, side), Vector3(length, _height, SEAL)),
		AABB(Vector3(-SEAL, 0, 0), Vector3(SEAL, _height, side)),
		AABB(Vector3(side, 0, 0), Vector3(SEAL, _height, side)),
	]


## 以腳底位置判斷：在 chunk 內、站在地面上，且離所有牆至少 margin。
func is_clear(feet: Vector3, margin: float) -> bool:
	if feet.x < margin or feet.z < margin or feet.x > side - margin or feet.z > side - margin:
		return false
	if absf(feet.y) > 0.5:
		return false
	var point: Vector2 = Vector2(feet.x, feet.z)
	for box: WallBoxes.Box in _boxes:
		if box.aabb.position.y >= HEAD:
			continue
		var low: Vector2 = Vector2(box.aabb.position.x, box.aabb.position.z)
		var high: Vector2 = Vector2(box.aabb.end.x, box.aabb.end.z)
		if point.distance_to(point.clamp(low, high)) < margin:
			return false
	return true


## 最靠近 chunk 中央、可以站人的 cell 中心。
func spawn_position() -> Vector3:
	var cells: Array[Vector2i] = []
	for z: int in MapGenerator.SIZE:
		for x: int in MapGenerator.SIZE:
			cells.append(Vector2i(x, z))
	var center: Vector2 = Vector2.ONE * (MapGenerator.SIZE - 1) / 2.0
	# 距離相同時用座標排序，結果才固定
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: float = center.distance_squared_to(Vector2(a))
		var db: float = center.distance_squared_to(Vector2(b))
		return a < b if is_equal_approx(da, db) else da < db)
	for margin: float in [SPAWN_MARGIN, PLAYER_RADIUS]:
		for cell: Vector2i in cells:
			var feet: Vector3 = Vector3((cell.x + 0.5) * _cell, 0, (cell.y + 0.5) * _cell)
			if is_clear(feet, margin):
				return feet
	return Vector3(side / 2.0, 0, side / 2.0)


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
