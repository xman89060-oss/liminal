extends RefCounted

var levels: Array[String] = LevelData.ids()
const SIZE: int = MapGenerator.SIZE


func _fingerprint(plan: ChunkPlan) -> String:
	var parts: Array = [plan.passage_to, plan.passage_kind, plan.clue, plan.clue_room, plan.zone["id"], plan.openings]
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		parts.append([room.template["id"], room.rotation, room.rect, room.seed])
	return str(parts)


func test_visit_order_does_not_matter() -> String:
	for id: String in levels:
		var forward: MapGenerator = LevelData.generator(7, id)
		var backward: MapGenerator = LevelData.generator(7, id)
		var first: Dictionary = {}
		for i: int in 20:
			first[i] = _fingerprint(forward.generate(Vector2i(i - 10, i * 3)))
		for i: int in range(19, -1, -1):
			if first[i] != _fingerprint(backward.generate(Vector2i(i - 10, i * 3))):
				return "%s 第 %d 個 chunk 結果不同" % [id, i]
	return ""


## 走遍每個 cell：同房間互通，跨房間必須有開口。
func test_chunks_are_filled_and_connected() -> String:
	for id: String in levels:
		var generator: MapGenerator = LevelData.generator(11, id)
		for i: int in 80:
			var coord: Vector2i = Vector2i(i % 20 - 10, i / 20 - 5)
			var plan: ChunkPlan = generator.generate(coord)
			if -1 in plan.cells:
				return "%s %s 有空格" % [id, coord]
			var seen: Dictionary = {Vector2i.ZERO: true}
			var queue: Array[Vector2i] = [Vector2i.ZERO]
			while not queue.is_empty():
				var cell: Vector2i = queue.pop_back()
				for dir: int in 4:
					var next: Vector2i = cell + MapGenerator.STEP[dir]
					if next.x < 0 or next.y < 0 or next.x >= SIZE or next.y >= SIZE or seen.has(next):
						continue
					if plan.room_at(cell.x, cell.y) == plan.room_at(next.x, next.y) or plan.openings.has(Vector3i(cell.x, cell.y, dir)):
						seen[next] = true
						queue.append(next)
			if seen.size() != SIZE * SIZE:
				return "%s %s 只連通 %d 格" % [id, coord, seen.size()]
	return ""


func test_borders_match_and_sockets_allow_them() -> String:
	for id: String in levels:
		var generator: MapGenerator = LevelData.generator(13, id)
		for i: int in 40:
			var coord: Vector2i = Vector2i(i % 10 - 5, i / 10 - 3)
			var here: ChunkPlan = generator.generate(coord)
			var east: ChunkPlan = generator.generate(coord + Vector2i(1, 0))
			var south: ChunkPlan = generator.generate(coord + Vector2i(0, 1))
			var count: int = 0
			for k: int in SIZE:
				if here.openings.has(Vector3i(SIZE - 1, k, MapGenerator.E)) != east.openings.has(Vector3i(0, k, MapGenerator.W)):
					return "%s %s 東側不一致" % [id, coord]
				if here.openings.has(Vector3i(k, SIZE - 1, MapGenerator.S)) != south.openings.has(Vector3i(k, 0, MapGenerator.N)):
					return "%s %s 南側不一致" % [id, coord]
				count += int(here.openings.has(Vector3i(SIZE - 1, k, MapGenerator.E)))
			if count == 0:
				return "%s %s 東側沒有開口" % [id, coord]
			for opening: Vector3i in here.openings:
				if not here.rooms[here.room_at(opening.x, opening.y)].sockets.has(opening):
					return "%s %s 開口不在 socket 上" % [id, coord]
	return ""


func test_each_region_has_a_passage() -> String:
	for id: String in levels:
		var size: int = int(LevelData.level(id)["passage_region"])
		var generator: MapGenerator = LevelData.generator(17, id)
		for region: Vector2i in [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(3, -2), Vector2i(-4, 5)]:
			var found: int = 0
			for i: int in size * size:
				var plan: ChunkPlan = generator.generate(region * size + Vector2i(i % size, i / size))
				if plan.passage_room >= 0:
					found += 1
					if not plan.rooms[plan.passage_room].has_tag("passage") or plan.passage_to.is_empty():
						return "%s %s 通道資料錯誤" % [id, region]
			if found == 0:
				return "%s %s 沒有通道" % [id, region]
	return ""


## 真正出口存在、周圍都是外觀不同的假出口，且四條線索都在其他世界。
func test_escape_and_clues() -> String:
	for world_seed: int in 12:
		var escape: EscapePlan = LevelData.escape_plan(world_seed)
		var generator: MapGenerator = LevelData.generator(world_seed, escape.level_id)
		var real: ChunkPlan = generator.generate(escape.chunk)
		if real.passage_to != "ESCAPE" or real.passage_kind != escape.kind or real.passage_room < 0:
			return "種子 %d 沒有真正出口" % world_seed
		for i: int in 9:
			var offset: Vector2i = Vector2i(i % 3 - 1, i / 3 - 1)
			if offset == Vector2i.ZERO:
				continue
			var fake: ChunkPlan = generator.generate(escape.chunk + offset)
			if fake.passage_to != "L0" or fake.passage_kind == escape.kind:
				return "種子 %d 的假出口錯誤" % world_seed
		if escape.clue_by_level.size() != 4 or escape.clue_by_level.has(escape.level_id):
			return "種子 %d 的線索分配錯誤" % world_seed
		for id: String in escape.clue_by_level:
			var host: MapGenerator = LevelData.generator(world_seed, id)
			var plan: ChunkPlan = host.generate(host.clue_chunk_for(Vector2i(2, 2)))
			if plan.clue != escape.clue_by_level[id] or plan.clue_room < 0:
				return "種子 %d 的 %s 沒有線索" % [world_seed, id]
	return ""


## 以 0.05 cell 為單位走訪房間內部，確認障礙物不會封住任何 socket。
func test_layouts_never_block_sockets() -> String:
	const K: int = 20
	for id: String in levels:
		for template: Dictionary in LevelData.rooms(id):
			for attempt: int in 8:
				var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
				room.template = template
				room.seed = attempt
				room.rect = Rect2i(0, 0, int(template["footprint"][0]), int(template["footprint"][1]))
				var w: int = room.rect.size.x * K
				var h: int = room.rect.size.y * K
				var blocked: PackedByteArray = []
				blocked.resize(w * h)
				for rect: Rect2 in RoomLayout.build(room):
					# 外擴 0.1 cell，約等於玩家半徑
					var grown: Rect2 = rect.grow(0.1)
					for z: int in range(maxi(0, int(grown.position.y * K)), mini(h, ceili(grown.end.y * K))):
						for x: int in range(maxi(0, int(grown.position.x * K)), mini(w, ceili(grown.end.x * K))):
							blocked[z * w + x] = 1
				var goals: Array[int] = []
				for raw: String in template["sockets"]:
					var parts: PackedStringArray = raw.split(",")
					var step: Vector2i = MapGenerator.STEP[MapGenerator.DIR_INDEX[parts[2]]]
					var x: int = clampi(parts[0].to_int() * K + K / 2 + step.x * K / 2, 0, w - 1)
					var z: int = clampi(parts[1].to_int() * K + K / 2 + step.y * K / 2, 0, h - 1)
					goals.append(z * w + x)
				if blocked[goals[0]] == 1:
					return "%s 的 socket 被擋住" % template["id"]
				var queue: Array[int] = [goals[0]]
				blocked[goals[0]] = 2
				while not queue.is_empty():
					var p: int = queue.pop_back()
					for q: int in [p - 1 if p % w > 0 else -1, p + 1 if p % w < w - 1 else -1, p - w, p + w]:
						if q >= 0 and q < w * h and blocked[q] == 0:
							blocked[q] = 2
							queue.append(q)
				for goal: int in goals:
					if blocked[goal] != 2:
						return "%s 有走不到的 socket" % template["id"]
	return ""


## 長視線上的房間交界要打開、隔間牆要拆掉，跨 chunk 邊界也一樣。
func test_vistas_open_straight_lines() -> String:
	var generator: MapGenerator = LevelData.generator(7, "L0")
	var checked: int = 0
	for i: int in 12:
		var coord: Vector2i = Vector2i(i % 4, i / 4)
		var plan: ChunkPlan = generator.generate(coord)
		var origin: Vector2i = coord * SIZE
		for z: int in SIZE:
			if generator.is_vista(MapGenerator.ROW, origin.y + z, origin.x + SIZE) and not plan.openings.has(Vector3i(SIZE - 1, z, MapGenerator.E)):
				return "%s 第 %d 列的東側邊界沒打開" % [coord, z]
			for x: int in SIZE - 1:
				if not generator.is_vista(MapGenerator.ROW, origin.y + z, origin.x + x):
					continue
				var here: ChunkPlan.PlacedRoom = plan.rooms[plan.room_at(x, z)]
				var there: ChunkPlan.PlacedRoom = plan.rooms[plan.room_at(x + 1, z)]
				var socket: Vector3i = Vector3i(x, z, MapGenerator.E)
				if here != there and here.sockets.has(socket) and there.sockets.has(Vector3i(x + 1, z, MapGenerator.W)):
					checked += 1
					if not plan.openings.has(socket):
						return "%s (%d,%d) 長視線被交界牆擋住" % [coord, x, z]
				if not here.template.get("layout", "empty") in ["stubs", "partitions"]:
					continue
				for rect: Rect2 in RoomLayout.build(here):
					if rect.intersects(Rect2(x + 0.25, z + 0.25, 0.5, 0.5)):
						return "%s (%d,%d) 長視線上還有牆" % [coord, x, z]
		for x: int in SIZE:
			for z: int in SIZE - 1:
				if not generator.is_vista(MapGenerator.COLUMN, origin.x + x, origin.y + z):
					continue
				var above: ChunkPlan.PlacedRoom = plan.rooms[plan.room_at(x, z)]
				var below: ChunkPlan.PlacedRoom = plan.rooms[plan.room_at(x, z + 1)]
				var south: Vector3i = Vector3i(x, z, MapGenerator.S)
				if above != below and above.sockets.has(south) and below.sockets.has(Vector3i(x, z + 1, MapGenerator.N)) and not plan.openings.has(south):
					return "%s (%d,%d) 直向長視線被交界牆擋住" % [coord, x, z]
	return "" if checked > 20 else "只檢查到 %d 個交界" % checked
