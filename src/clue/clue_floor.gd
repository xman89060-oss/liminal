extends RefCounted
## 地上小物要擺在哪裡、多高。只讀地圖資料。

## 小物從中心往外的範圍，整個要放在平地上
const REACH: float = 0.7


## 房間的水深（公尺），沒有水時為 0。
static func water_depth(plan: ChunkPlan, x: int, z: int) -> float:
	return float(plan.rooms[plan.room_at(x, z)].template.get("water", 0.0))


## 物品擺放的高度：地面；有水時浮在水面。
static func rest_height(plan: ChunkPlan, level: Dictionary, at: Vector2) -> float:
	var cell_size: float = level["cell_size"]
	var x: int = floori(at.x / cell_size)
	var z: int = floori(at.y / cell_size)
	for piece: Dictionary in RoomRelief.pieces(plan.rooms[plan.room_at(x, z)], level):
		if (piece["rect"] as Rect2).has_point(at) and not str(piece["fill"]).is_empty():
			return RoomRelief.LIQUID_LEVEL[piece["fill"]]
	return RoomRelief.height_at(plan, level, at) + water_depth(plan, x, z)


## 線索房間裡沒有柱子、隔間、家具，且不跨在坡道或落差上的地面位置（公尺）。優先 cell 中央。
static func spot(plan: ChunkPlan, level: Dictionary, random: RandomNumberGenerator) -> Vector2:
	var cell_size: float = level["cell_size"]
	var room: ChunkPlan.PlacedRoom = plan.rooms[plan.clue_room]
	var blocked: Array[Rect2] = []
	for rect: Rect2 in RoomLayout.build(room):
		blocked.append(Rect2(rect.position * cell_size, rect.size * cell_size).grow(0.6))
	for offsets: Array in [[Vector2(0.5, 0.5)], [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]]:
		var pool: Array[Vector2] = []
		for z: int in range(room.rect.position.y, room.rect.end.y):
			for x: int in range(room.rect.position.x, room.rect.end.x):
				for offset: Vector2 in offsets:
					var point: Vector2 = (Vector2(x, z) + offset) * cell_size
					if not blocked.any(func(rect: Rect2) -> bool: return rect.has_point(point)) and _is_flat(plan, level, point):
						pool.append(point)
		if not pool.is_empty():
			return pool[random.randi_range(0, pool.size() - 1)]
	return Rect2(room.rect).get_center() * cell_size


static func _is_flat(plan: ChunkPlan, level: Dictionary, point: Vector2) -> bool:
	var height: float = RoomRelief.height_at(plan, level, point)
	for i: int in 8:
		if not is_equal_approx(RoomRelief.height_at(plan, level, point + Vector2.from_angle(i * PI / 4.0) * REACH), height):
			return false
	return true
