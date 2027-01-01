class_name DebugTeleport
extends RefCounted
## 除錯用的傳送目的地計算。只讀地圖資料，不碰節點。
## 各 to_* 回傳 {"level_id", "chunk", "position", "yaw"}，沒有目的地時回傳空字典。

## 落點離障礙物的距離：玩家半徑 0.3 公尺再留一點餘裕
const CLEARANCE: float = 0.35
const LIFT: float = 0.05
const HEIGHT: float = 1.75
## 周圍一圈和腳下的高度差在這個範圍內算平地
const FLAT: float = 0.05
## 一格內依序嘗試的站立點：中央被家具佔住時往邊上找，大型家具旁只剩格線附近站得下
const SPOTS: Array[Vector2] = [
	Vector2(0.5, 0.5), Vector2(0.5, 0.15), Vector2(0.5, 0.85), Vector2(0.15, 0.5), Vector2(0.85, 0.5),
	Vector2(0.5, 0.02), Vector2(0.5, 0.98), Vector2(0.02, 0.5), Vector2(0.98, 0.5),
	Vector2(0.02, 0.02), Vector2(0.98, 0.02), Vector2(0.02, 0.98), Vector2(0.98, 0.98),
]


static func chunk_of(position: Vector3, level: Dictionary) -> Vector2i:
	var size: float = MapGenerator.SIZE * float(level["cell_size"])
	return Vector2i(floori(position.x / size), floori(position.z / size))


## chunk 內的 cell 座標（0 到 15）
static func cell_of(position: Vector3, level: Dictionary) -> Vector2i:
	var cell: float = level["cell_size"]
	return Vector2i(posmod(floori(position.x / cell), MapGenerator.SIZE), posmod(floori(position.z / cell), MapGenerator.SIZE))


static func to_chunk(world_seed: int, level_id: String, coord: Vector2i) -> Dictionary:
	var plan: ChunkPlan = LevelData.generator(world_seed, level_id).generate(coord)
	return _near(plan, level_id, Vector2i.ONE * (MapGenerator.SIZE / 2))


## 本 chunk 有通道就用本 chunk，否則用所在區域保證有通道的 chunk。
## 落在通道房間門外並面向門口，避免一傳到就踩進觸發區。
static func to_passage(world_seed: int, level_id: String, from: Vector2i) -> Dictionary:
	var generator: MapGenerator = LevelData.generator(world_seed, level_id)
	var plan: ChunkPlan = generator.generate(from)
	if plan.passage_room < 0:
		plan = generator.generate(generator.passage_chunk_for(from))
	if plan.passage_room < 0:
		return {}
	var room: ChunkPlan.PlacedRoom = plan.rooms[plan.passage_room]
	var inside: Rect2i = Rect2i(0, 0, MapGenerator.SIZE, MapGenerator.SIZE)
	var blocked: Array[Rect2] = _blocked(plan, level_id)
	for opening: Vector3i in plan.openings:
		var inner: Vector2i = Vector2i(opening.x, opening.y)
		var step: Vector2i = MapGenerator.STEP[opening.z]
		var outer: Vector2i = inner + step
		if not room.rect.has_point(inner) or room.rect.has_point(outer) or not inside.has_point(outer):
			continue
		var point: Vector3 = _spot(plan, level_id, blocked, outer)
		if point != Vector3.INF:
			# yaw 0 面向 -Z；要面向 -step（回頭看門）
			return _result(plan, level_id, point, atan2(step.x, step.y))
	return _near(plan, level_id, room.rect.position + room.rect.size / 2)


## 只有藏著線索的世界有目的地。
static func to_clue(world_seed: int, level_id: String, from: Vector2i) -> Dictionary:
	var generator: MapGenerator = LevelData.generator(world_seed, level_id)
	var plan: ChunkPlan = generator.generate(generator.clue_chunk_for(from))
	if plan.clue_room < 0:
		return {}
	var rect: Rect2i = plan.rooms[plan.clue_room].rect
	return _near(plan, level_id, rect.position + rect.size / 2)


## 真正出口，可能在別的世界。
static func to_exit(world_seed: int) -> Dictionary:
	var escape: EscapePlan = LevelData.escape_plan(world_seed)
	return to_passage(world_seed, escape.level_id, escape.chunk)


## 離 target 最近、站得下的位置。
static func _near(plan: ChunkPlan, level_id: String, target: Vector2i) -> Dictionary:
	var cells: Array[Vector2i] = []
	for z: int in MapGenerator.SIZE:
		for x: int in MapGenerator.SIZE:
			cells.append(Vector2i(x, z))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = (a - target).length_squared()
		var db: int = (b - target).length_squared()
		return da < db if da != db else a < b)
	var blocked: Array[Rect2] = _blocked(plan, level_id)
	for cell: Vector2i in cells:
		var point: Vector3 = _spot(plan, level_id, blocked, cell)
		if point != Vector3.INF:
			return _result(plan, level_id, point, 0.0)
	return {}


## 玩家身高範圍內有碰撞的牆與家具，投影到地面並加上玩家半徑（chunk 本地，公尺）。
## 直接向建造模組要碰撞盒：家具實際占地比 RoomLayout 的矩形大。
static func _blocked(plan: ChunkPlan, level_id: String) -> Array[Rect2]:
	var level: Dictionary = LevelData.level(level_id)
	var boxes: Array[AABB] = []
	for box: WallBoxes.Box in WallBoxes.walls(plan, level) + WallBoxes.obstacles(plan, level):
		boxes.append(box.aabb)
	boxes.append_array(PropBuilder.collect(plan, level).solids)
	var out: Array[Rect2] = []
	for box: AABB in boxes:
		if box.position.y < HEIGHT and box.end.y > LIFT:
			out.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(CLEARANCE))
	return out


## cell 內可站立的點：x、z 是 cell 單位（chunk 原點），y 是地面高度（公尺）；沒有時回傳 Vector3.INF。
## 優先層地板，其次下沉區底部與高台頂，坡道上不落腳。
static func _spot(plan: ChunkPlan, level_id: String, blocked: Array[Rect2], cell: Vector2i) -> Vector3:
	var level: Dictionary = LevelData.level(level_id)
	var size: float = level["cell_size"]
	var fallback: Vector3 = Vector3.INF
	for offset: Vector2 in SPOTS:
		var point: Vector2 = Vector2(cell) + offset
		if blocked.any(func(rect: Rect2) -> bool: return rect.has_point(point * size)):
			continue
		var height: float = _flat_height(plan, level, point * size)
		if is_zero_approx(height):
			return Vector3(point.x, height, point.y)
		if height != INF and fallback == Vector3.INF:
			fallback = Vector3(point.x, height, point.y)
	return fallback


## 周圍一圈和腳下同高時回傳該高度，否則回傳 INF。
static func _flat_height(plan: ChunkPlan, level: Dictionary, at: Vector2) -> float:
	var height: float = RoomRelief.height_at(plan, level, at)
	for i: int in 8:
		if absf(RoomRelief.height_at(plan, level, at + Vector2.from_angle(i * PI / 4.0) * CLEARANCE) - height) > FLAT:
			return INF
	return height


static func _result(plan: ChunkPlan, level_id: String, point: Vector3, yaw: float) -> Dictionary:
	var cell: float = LevelData.level(level_id)["cell_size"]
	var origin: Vector2 = Vector2(plan.coord * MapGenerator.SIZE)
	var flat: Vector2 = (origin + Vector2(point.x, point.z)) * cell
	return {"level_id": level_id, "chunk": plan.coord, "position": Vector3(flat.x, point.y + LIFT, flat.y), "yaw": yaw}
