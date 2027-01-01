class_name ChunkSpace
extends RefCounted
## 一個 chunk 裡可站立的空間：檢查位置、挑落點與面向。座標一律是樓層座標。純資料。
## 地面高度（下沉區、高台、坡道）來自 RoomRelief。

const PLAYER_RADIUS: float = 0.3
## 出生時周圍多留一點空間，才不會一睜眼就貼著牆
const SPAWN_MARGIN: float = 0.6
## 高於玩家頭頂的門楣不算阻擋
const HEAD: float = 1.75
## 貼地的薄片不算阻擋
const SILL: float = 0.05
const SIGHT_STEP: float = 0.25
## 腳邊地面比腳底高出超過這個值，就是陷在高台或坑壁裡；坡面上的膠囊本來就略低於高側
const LEDGE: float = 0.25
## 腳底離地面超過這個值就不算站在這裡
const FLOOR_SLACK: float = 0.5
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
## 高度不是 0 的地面片段（RoomRelief，chunk 本地公尺）
var _relief: Array[Dictionary] = []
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
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		_relief.append_array(RoomRelief.pieces(room, level))
	_boxes.append_array(PropBuilder.collect(plan, level).solids)
	if plan.passage_room >= 0:
		_passage = plan.rooms[plan.passage_room].rect


static func chunk_at(position: Vector3, level: Dictionary) -> Vector2i:
	var size: float = MapGenerator.SIZE * float(level["cell_size"])
	return Vector2i(floori(position.x / size), floori(position.z / size))


## 以腳底位置判斷：在這個 chunk 內、站在地面上，且離所有牆與家具至少 margin。
## 停在落差邊緣時腳底會低於高側、中心已在低側上方，所以高度只要求落在附近地面之間。
func is_clear(feet: Vector3, margin: float) -> bool:
	var local: Vector3 = feet - origin
	if local.x < 0.0 or local.z < 0.0 or local.x > side or local.z > side:
		return false
	var point: Vector2 = Vector2(local.x, local.z)
	var ground: float = _ground(point)
	# 坑的上方到層地板之間都接受，掉下去不會受傷也一定走得回來
	var ceiling: float = maxf(0.0, _highest(point, PLAYER_RADIUS + 0.01)) + FLOOR_SLACK
	if local.y < ground - FLOOR_SLACK or local.y > ceiling:
		return false
	if _highest(point, margin) - local.y > LEDGE:
		return false
	for box: AABB in _boxes:
		if box.position.y >= ground + HEAD or box.end.y <= ground + SILL:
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
			var spot: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * _cell
			var feet: Vector3 = origin + Vector3(spot.x, 0, spot.y)
			# 落點一律在層地板：不在坑裡、高台上或坡道上醒來
			if _is_level(spot, margin) and is_clear(feet, margin):
				return feet
	return origin + Vector3(side / 2.0, 0, side / 2.0)


func _ground(point: Vector2) -> float:
	for piece: Dictionary in _relief:
		if (piece["rect"] as Rect2).has_point(point):
			return RoomRelief.sample(piece, point)
	return 0.0


## 圓心與半徑 radius 的圓周上（八個方向）最高的地面。
func _highest(point: Vector2, radius: float) -> float:
	var best: float = _ground(point)
	for i: int in 8:
		best = maxf(best, _ground(point + Vector2.from_angle(i * PI / 4.0) * radius))
	return best


## radius 範圍內沒有任何高低差。
func _is_level(point: Vector2, radius: float) -> bool:
	return not _relief.any(func(piece: Dictionary) -> bool: return (piece["rect"] as Rect2).grow(radius).has_point(point))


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
