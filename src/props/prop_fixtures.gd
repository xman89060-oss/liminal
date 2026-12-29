extends RefCounted
## 靠牆的置物櫃與架子，以及天花板管線。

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
	for i: int in count:
		var x: float = -length * 0.5 + (i + 0.5) * step
		batch.box(Vector3(x, height * 0.5, z), Vector3(step - 0.02, height, depth))
		if random.randf() < missing:
			# 櫃門不見了：露出黑洞般的內部與一片層板
			batch.plate(Vector3(x, height * 0.5, front), Vector2(step - 0.08, height - 0.12), -1)
			batch.plate(Vector3(x, 1.1, front - 0.002), Vector2(step - 0.08, 0.03), -1, "prop")
		else:
			batch.plate(Vector3(x + step * 0.28, 0.85, front), Vector2(0.03, 0.16), -1)
			for slot: int in 3:
				batch.plate(Vector3(x, 1.3 - slot * 0.06, front), Vector2(step * 0.5, 0.018), -1)
	return {"depth": depth, "height": height}


static func _shelf(batch: PropBatch, length: float, linen: bool, random: RandomNumberGenerator) -> Dictionary:
	var depth: float = 0.4
	var height: float = FIXTURE_HEIGHT
	var z: float = -WALL_GAP - depth * 0.5
	for x: float in [-1.0, 1.0]:
		batch.box(Vector3(x * (length * 0.5 - 0.02), height * 0.5, z), Vector3(0.04, height, depth), "trim")
	for y: float in [0.12, 0.57, 1.02, height - 0.03]:
		batch.box(Vector3(0, y, z), Vector3(length, 0.035, depth))
		if not linen or y > 1.1:
			continue
		# 全是同一條毛巾：大小一致，只有疊數不同
		for i: int in floori(length / 0.5):
			var stack: float = 0.09 * random.randi_range(1, 4)
			batch.box(Vector3(-length * 0.5 + 0.27 + i * 0.5, y + 0.02 + stack * 0.5, z), Vector3(0.36, stack, 0.3))
	return {"depth": depth, "height": height}


## 沿房間長邊的天花板管線；高度在門框之上，不需要碰撞。
static func pipes(batch: PropBatch, room: ChunkPlan.PlacedRoom, cell: float, ceiling: float, crossing: bool, random: RandomNumberGenerator) -> void:
	var size: Vector2 = Vector2(room.rect.size) * cell
	var start: Vector2 = Vector2(room.rect.position) * cell
	var turned: bool = size.y > size.x
	var length: float = maxf(size.x, size.y)
	var span: float = minf(size.x, size.y)
	var center: Vector2 = start + size * 0.5
	batch.place(Vector3(center.x, 0, center.y), 1 if turned else 0)
	var side: float = -1.0 if random.randi_range(0, 1) == 0 else 1.0
	# 放在側邊，避開格子中央的燈
	var z: float = side * (span * 0.5 - 0.22)
	var runs: Array = [[z, ceiling - 0.12, 0.09], [z - side * 0.28, ceiling - 0.09, 0.05], [-z, ceiling - 0.14, 0.06]]
	for i: int in runs.size():
		if i == 2 and random.randf() < 0.5:
			continue
		var run: Array = runs[i]
		batch.pipe(Vector3(-length * 0.5 + 0.02, run[1], run[0]), Vector3(length * 0.5 - 0.02, run[1], run[0]), run[2])
	for i: int in roundi(length / cell):
		batch.box(Vector3(-length * 0.5 + (i + 0.5) * cell, ceiling - 0.1, z - side * 0.13), Vector3(0.07, 0.2, 0.5), "trim")
	if crossing:
		for x: float in [-0.3, 0.25]:
			var at: float = x * length * 0.5
			batch.pipe(Vector3(at, ceiling - 0.2, -span * 0.5 + 0.02), Vector3(at, ceiling - 0.2, span * 0.5 - 0.02), 0.07)


## 閥門間：貼牆的直管與轉輪，正面朝房內。
static func valve(batch: PropBatch, ceiling: float) -> Dictionary:
	var z: float = -WALL_GAP - 0.14
	batch.pipe(Vector3(0, 0, z), Vector3(0, ceiling, z), 0.11, 8)
	batch.pipe(Vector3(0, 1.1, z - 0.08), Vector3(0, 1.1, z - 0.2), 0.03, 6)
	batch.pipe(Vector3(0, 1.1, z - 0.17), Vector3(0, 1.1, z - 0.22), 0.2, 8, "prop", true)
	return {"depth": 0.36, "height": ceiling}
