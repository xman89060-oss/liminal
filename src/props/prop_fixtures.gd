extends RefCounted
## 靠牆的置物櫃與架子（管線與閥門在 prop_plumbing.gd）。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")

## 櫃體與牆中線的距離：最厚的牆（cell 5 m）半厚 0.125 m。
const WALL_GAP: float = 0.14
## 櫃架上緣低於門牌下緣（約 1.56 m），才不會擋住座標。
const FIXTURE_HEIGHT: float = 1.5
## 兩面牆交會處讓開的長度
const CORNER: float = 0.6
## 旁邊是開口時讓開的長度，門才走得過
const DOORWAY: float = 0.9


## 房間外緣每一段實牆上的可用區間。
## 回傳 {origin: 牆中線上的中點, facing: 朝房內, length}，單位公尺、chunk 座標。
static func wall_runs(plan: ChunkPlan, room: ChunkPlan.PlacedRoom, cell: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z: int in range(room.rect.position.y, room.rect.end.y):
		for x: int in range(room.rect.position.x, room.rect.end.x):
			for dir: int in 4:
				var at: Vector2i = Vector2i(x, z)
				if not _is_wall(plan, room, at, dir):
					continue
				# along 為牆的 +X 或 +Z 方向
				var along: int = MapGenerator.E if dir % 2 == 0 else MapGenerator.S
				var from: float = _inset(plan, room, at, dir, (along + 2) % 4)
				var to: float = cell - _inset(plan, room, at, dir, along)
				if to - from < 0.5:
					continue
				var middle: float = (from + to) * 0.5
				var point: Vector2 = Vector2(x, z) * cell
				match dir:
					MapGenerator.N:
						point += Vector2(middle, 0)
					MapGenerator.S:
						point += Vector2(middle, cell)
					MapGenerator.W:
						point += Vector2(0, middle)
					MapGenerator.E:
						point += Vector2(cell, middle)
				out.append({"origin": Vector3(point.x, 0, point.y), "facing": (dir + 2) % 4, "length": to - from})
	return out


static func _is_wall(plan: ChunkPlan, room: ChunkPlan.PlacedRoom, at: Vector2i, dir: int) -> bool:
	return not room.rect.has_point(at + MapGenerator.STEP[dir]) and not plan.openings.has(Vector3i(at.x, at.y, dir))


static func _inset(plan: ChunkPlan, room: ChunkPlan.PlacedRoom, at: Vector2i, wall: int, end: int) -> float:
	if plan.openings.has(Vector3i(at.x, at.y, end)):
		return DOORWAY
	if _is_wall(plan, room, at, end):
		return CORNER
	var next: Vector2i = at + MapGenerator.STEP[end]
	if room.rect.has_point(next) and plan.openings.has(Vector3i(next.x, next.y, wall)):
		return 0.1
	return 0.0


## 目前擺放點在牆中線上、正面朝房內時，畫一段櫃子。回傳 {depth, height}。
static func build(style: String, batch: PropBatch, length: float, random: RandomNumberGenerator) -> Dictionary:
	if style == "lockers" or style == "broken_lockers":
		return _lockers(batch, length, 0.15 if style == "broken_lockers" else 0.0, random)
	return _shelf(batch, length, style == "linen_shelf", random)


static func _lockers(batch: PropBatch, length: float, missing: float, random: RandomNumberGenerator) -> Dictionary:
	var depth: float = 0.42
	var height: float = FIXTURE_HEIGHT
	var count: int = maxi(1, floori(length / 0.45))
	var step: float = length / count
	var z: float = -WALL_GAP - depth * 0.5
	var front: float = -WALL_GAP - depth - 0.004
	# 底座內縮、櫃身抬高，頂蓋微微外凸
	batch.box(Vector3(0, 0.035, z + 0.02), Vector3(length - 0.02, 0.07, depth - 0.06), "trim")
	batch.soft(Vector3(0, height - 0.015, z - 0.008), Vector3(length, 0.03, depth + 0.016), "prop", 0.008)
	for i: int in count:
		var x: float = -length * 0.5 + (i + 0.5) * step
		batch.box(Vector3(x, height * 0.5 + 0.02, z), Vector3(step - 0.012, height - 0.1, depth))
		if random.randf() < missing:
			# 櫃門不見了：露出黑洞般的內部與一片層板
			batch.plate(Vector3(x, height * 0.5, front), Vector2(step - 0.08, height - 0.16), -1)
			batch.plate(Vector3(x, 1.1, front - 0.002), Vector2(step - 0.08, 0.03), -1, "prop")
			continue
		var face: float = front
		if batch.fine:
			batch.box(Vector3(x, height * 0.5 + 0.02, front - 0.002), Vector3(step - 0.055, height - 0.16, 0.016))
			face = front - 0.012
			batch.box(Vector3(x + step * 0.28, 0.85, face - 0.012), Vector3(0.026, 0.14, 0.022), "trim")
		else:
			batch.plate(Vector3(x + step * 0.28, 0.85, face), Vector2(0.03, 0.16), -1)
		for slot: int in 3:
			batch.plate(Vector3(x, 1.3 - slot * 0.06, face - 0.001), Vector2(step * 0.5, 0.018), -1)
	return {"depth": depth, "height": height}


static func _shelf(batch: PropBatch, length: float, linen: bool, random: RandomNumberGenerator) -> Dictionary:
	var depth: float = 0.4
	var height: float = FIXTURE_HEIGHT
	var z: float = -WALL_GAP - depth * 0.5
	for x: float in [-1.0, 1.0]:
		var end: float = x * (length * 0.5 - 0.02)
		if not batch.fine:
			batch.box(Vector3(end, height * 0.5, z), Vector3(0.04, height, depth), "trim")
			continue
		for side: float in [-1.0, 1.0]:
			batch.pipe(Vector3(end, 0, z + side * (depth * 0.5 - 0.02)), Vector3(end, height, z + side * (depth * 0.5 - 0.02)), 0.018)
	for y: float in [0.12, 0.57, 1.02, height - 0.03]:
		batch.box(Vector3(0, y, z), Vector3(length, 0.025, depth))
		if batch.fine:
			batch.box(Vector3(0, y - 0.008, z - depth * 0.5 + 0.006), Vector3(length, 0.042, 0.012), "trim")
		if not linen or y > 1.1:
			continue
		# 全是同一條毛巾：大小一致，只有疊數不同
		for i: int in floori(length / 0.5):
			var stack: float = 0.09 * random.randi_range(1, 4)
			var x: float = -length * 0.5 + 0.27 + i * 0.5
			batch.soft(Vector3(x, y + 0.012 + stack * 0.5, z), Vector3(0.36, stack, 0.3), "prop", 0.035)
	return {"depth": depth, "height": height}
