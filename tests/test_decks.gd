extends RefCounted
## M6-C：層、地洞、坡道、樓梯、深井的生成。世界是接上測試用連通件的 L0。

const DataValidator: GDScript = preload("res://tools/data_validator.gd")
const SIZE: int = MapGenerator.SIZE
const WORLD_SEED: int = 21
const DECKS: Array[int] = [-1, 0, 1]
const LOWER: int = ChunkPlan.PlacedRoom.LINK_LOWER
const UPPER: int = ChunkPlan.PlacedRoom.LINK_UPPER
const SHAFT: int = ChunkPlan.PlacedRoom.LINK_SHAFT


func _links() -> Array:
	var opening: Dictionary = {"openings": [[1, 1, 1, 1]]}
	return [
		{"id": "L0_t_hole", "footprint": [3, 3], "sockets": ["1,0,N,wide", "1,2,S,wide", "0,1,W,wide", "2,1,E,wide"], "tags": ["link"], "link": "hole", "params": opening},
		{"id": "L0_t_hole_dead_end", "footprint": [3, 3], "sockets": ["1,0,N,wide"], "tags": ["link"], "link": "hole", "params": opening},
		{"id": "L0_t_ramp", "footprint": [2, 5], "sockets": ["1,0,N,wide", "1,4,S,wide", "1,2,E,wide", "0,0,W,wide"], "sockets_top": ["0,4,S,wide", "1,0,N,wide"], "tags": ["link"], "link": "ramp"},
		{"id": "L0_t_stairs", "footprint": [3, 3], "sockets": ["2,2,S,wide", "0,0,N,wide"], "sockets_top": ["1,0,N,wide", "2,0,E,wide"], "tags": ["link"], "link": "stairs"},
		{"id": "L0_t_shaft", "footprint": [4, 4], "sockets": ["0,0,N,wide", "3,3,S,wide", "0,3,W,wide", "3,0,E,wide"], "tags": ["link"], "link": "shaft"},
	]


func _level(changes: Dictionary = {}) -> Dictionary:
	var level: Dictionary = LevelData.level("L0").duplicate(true)
	var decks: Dictionary = {"min": -1, "max": 1, "pitch": 4.8, "link_region": 2, "link_rate": 0.5, "links": {"hole": 3, "ramp": 1, "stairs": 1}, "shaft_rate": 0.1}
	decks.merge(changes, true)
	level["decks"] = decks
	return level


func _generator(changes: Dictionary = {}, escape: EscapePlan = null, world_seed: int = WORLD_SEED) -> MapGenerator:
	return MapGenerator.new(world_seed, _level(changes), LevelData.rooms("L0") + _links(), escape)


## 沒有 decks 的同一個世界。
func _flat(escape: EscapePlan = null) -> MapGenerator:
	return MapGenerator.new(WORLD_SEED, LevelData.level("L0"), LevelData.rooms("L0"), escape)


func _coords() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in 36:
		out.append(Vector2i(i % 6 - 3, i / 6 - 3))
	return out


func _fingerprint(plan: ChunkPlan) -> String:
	var parts: Array = [plan.deck, plan.passage_room, plan.passage_to, plan.passage_kind, plan.clue, plan.clue_room, plan.zone["id"], plan.openings]
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		parts.append([room.template["id"], room.rotation, room.rect, room.seed, room.link_side])
	return str(parts)


func _link_rooms(plan: ChunkPlan, side: int) -> Array[ChunkPlan.PlacedRoom]:
	var out: Array[ChunkPlan.PlacedRoom] = []
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		if room.link_side == side:
			out.append(room)
	return out


## 測試用的假資料要符合驗證器，否則下面測的不是真實情況。
func test_fixture_data_is_valid() -> String:
	var levels: Dictionary = {}
	var rooms: Dictionary = {}
	for id: String in LevelData.ids():
		levels[id] = LevelData.level(id)
		rooms[id] = LevelData.rooms(id)
	levels["L0"] = _level()
	rooms["L0"] = rooms["L0"] + _links()
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/registry.json"))
	return "\n".join(DataValidator.new().validate(registry, levels, rooms))


func test_generation_is_independent_of_visit_order() -> String:
	var forward: MapGenerator = _generator()
	var backward: MapGenerator = _generator()
	var keys: Array[Vector3i] = []
	for coord: Vector2i in _coords().slice(0, 12):
		for deck: int in DECKS:
			keys.append(Vector3i(coord.x, coord.y, deck))
	var first: Dictionary = {}
	for key: Vector3i in keys:
		first[key] = _fingerprint(forward.generate(Vector2i(key.x, key.y), key.z))
	keys.reverse()
	for key: Vector3i in keys:
		backward.slab_links(Vector2i(key.x, key.y), 0)
		if first[key] != _fingerprint(backward.generate(Vector2i(key.x, key.y), key.z)):
			return "%s 結果不同" % key
	return ""


## 0 層沿用原本的亂數 key：沒有連通件的 chunk 與沒有 decks 時完全相同。
func test_deck_zero_without_links_equals_flat_world() -> String:
	# max = 0 讓 0 層是最高層，挑高房才和平面世界一樣可以出現
	var generator: MapGenerator = _generator({"max": 0, "link_rate": 0.3, "shaft_rate": 0.0})
	var flat: MapGenerator = _flat()
	var compared: int = 0
	for coord: Vector2i in _coords():
		var plan: ChunkPlan = generator.generate(coord)
		if plan.rooms.any(func(room: ChunkPlan.PlacedRoom) -> bool: return room.link_side != 0):
			continue
		compared += 1
		if _fingerprint(plan) != _fingerprint(flat.generate(coord)):
			return "%s 和平面世界不同" % coord
	return "" if compared >= 8 else "只比到 %d 個 chunk" % compared


func test_both_decks_place_the_same_link() -> String:
	# 兩個生成器各管一層，確認不是靠共用狀態對齊
	var below: MapGenerator = _generator()
	var above: MapGenerator = _generator()
	var seen: Dictionary = {}
	for coord: Vector2i in _coords():
		for slab: int in [-1, 0]:
			var entries: Array[Dictionary] = below.slab_links(coord, slab)
			var lower: ChunkPlan = below.generate(coord, slab)
			var upper: ChunkPlan = above.generate(coord, slab + 1)
			if entries.size() == 1 and entries[0]["template"]["link"] == "shaft":
				continue
			var bottoms: Array[ChunkPlan.PlacedRoom] = _link_rooms(lower, LOWER)
			var tops: Array[ChunkPlan.PlacedRoom] = _link_rooms(upper, UPPER)
			if bottoms.size() != entries.size() or tops.size() != entries.size():
				return "%s 樓板 %d 的連通件數量不符" % [coord, slab]
			if entries.is_empty():
				continue
			var template: Dictionary = entries[0]["template"]
			var turn: int = entries[0]["turn"]
			var rect: Rect2i = entries[0]["rect"]
			seen[template["link"]] = true
			for room: ChunkPlan.PlacedRoom in [bottoms[0], tops[0]]:
				if room.template["id"] != template["id"] or room.rotation != turn or room.rect != rect:
					return "%s 樓板 %d 兩端擺放不同" % [coord, slab]
			if bottoms[0].seed != tops[0].seed:
				return "%s 樓板 %d 兩端 seed 不同" % [coord, slab]
			if bottoms[0].sockets != RoomPlacer.turned_sockets(template["sockets"], template["footprint"], turn, rect.position):
				return "%s 下端 socket 錯誤" % coord
			if tops[0].sockets != RoomPlacer.turned_sockets(template.get("sockets_top", template["sockets"]), template["footprint"], turn, rect.position):
				return "%s 上端 socket 錯誤" % coord
	return "" if seen.size() == 3 else "只出現 %s" % [seen.keys()]


## 偶數樓板在西半、奇數樓板在東半，都不碰 chunk 邊緣。
func test_links_keep_to_their_columns() -> String:
	var generator: MapGenerator = _generator({"min": null, "max": null, "link_rate": 1.0, "shaft_rate": 0.0})
	for coord: Vector2i in _coords():
		for slab: int in range(-3, 3):
			var entries: Array[Dictionary] = generator.slab_links(coord, slab)
			if entries.size() != 1:
				return "%s 樓板 %d 沒有連通件" % [coord, slab]
			var rect: Rect2i = entries[0]["rect"]
			var low: int = 1 if posmod(slab, 2) == 0 else 9
			var high: int = 8 if posmod(slab, 2) == 0 else 15
			if rect.position.x < low or rect.end.x > high or rect.position.y < 1 or rect.end.y > SIZE - 1:
				return "%s 樓板 %d 超出範圍：%s" % [coord, slab, rect]
	return ""


## 回程保證：每個 link_region 有一個 chunk，每片樓板都有坡道或樓梯。
func test_every_region_has_a_two_way_link_on_every_slab() -> String:
	for size: int in [1, 2, 4]:
		var generator: MapGenerator = _generator({"link_region": size, "link_rate": 0.0, "shaft_rate": 0.5})
		for region: Vector2i in [Vector2i(0, 0), Vector2i(-1, -1), Vector2i(3, -2)]:
			var chunk: Vector2i = generator.link_chunk_for(region * size)
			if Vector2i(floori(float(chunk.x) / size), floori(float(chunk.y) / size)) != region:
				return "link_chunk_for 跑出區域 %s" % region
			for slab: int in [-1, 0]:
				var entries: Array[Dictionary] = generator.slab_links(chunk, slab)
				if entries.size() != 1 or not entries[0]["template"]["link"] in ["ramp", "stairs"]:
					return "%s 樓板 %d 沒有雙向連通件" % [chunk, slab]
			for i: int in size * size:
				var other: Vector2i = region * size + Vector2i(i % size, i / size)
				var entries: Array[Dictionary] = generator.slab_links(other, 0)
				if other != chunk and not entries.is_empty() and entries[0]["template"]["link"] != "shaft":
					return "link_rate 0 時 %s 不該有連通件" % other
	return ""


func test_shaft_runs_through_every_deck() -> String:
	var generator: MapGenerator = _generator({"shaft_rate": 1.0})
	for coord: Vector2i in _coords().slice(0, 12):
		var is_link_chunk: bool = generator.link_chunk_for(coord) == coord
		var rects: Array[Rect2i] = []
		for deck: int in DECKS:
			var plan: ChunkPlan = generator.generate(coord, deck)
			var shafts: Array[ChunkPlan.PlacedRoom] = _link_rooms(plan, SHAFT)
			if is_link_chunk:
				if not shafts.is_empty():
					return "回程保證的 chunk %s 不該有深井" % coord
				continue
			if shafts.size() != 1 or not _link_rooms(plan, LOWER).is_empty() or not _link_rooms(plan, UPPER).is_empty():
				return "%s 第 %d 層的深井錯誤" % [coord, deck]
			rects.append(shafts[0].rect)
		if is_link_chunk:
			continue
		if rects[0] != rects[1] or rects[1] != rects[2]:
			return "%s 深井沒有上下對齊" % coord
		for slab: int in [-1, 0]:
			var entries: Array[Dictionary] = generator.slab_links(coord, slab)
			if entries.size() != 1 or entries[0]["rect"] != rects[0]:
				return "%s 樓板 %d 沒有深井開口" % [coord, slab]
		if not generator.slab_links(coord, 1).is_empty() or not generator.slab_links(coord, -2).is_empty():
			return "%s 世界外面不該有樓板" % coord
	return ""


func test_single_deck_world_can_have_shafts() -> String:
	var level: Dictionary = _level()
	level["decks"] = {"min": 0, "max": 0, "pitch": 4.8, "shaft_rate": 1.0}
	var generator: MapGenerator = MapGenerator.new(WORLD_SEED, level, LevelData.rooms("L0") + _links())
	var plan: ChunkPlan = generator.generate(Vector2i(2, 3))
	if _link_rooms(plan, SHAFT).size() != 1:
		return "單層世界沒有深井"
	return "" if generator.slab_links(Vector2i(2, 3), 0).is_empty() else "單層世界沒有樓板"


## 連通件放滿時：每層仍全部連通、修復沒有丟掉連通件，通道的有無和平面世界一樣。
func test_full_links_stay_connected_and_keep_passages() -> String:
	var generator: MapGenerator = _generator({"link_rate": 1.0})
	var flat: MapGenerator = _flat()
	for coord: Vector2i in _coords():
		for deck: int in DECKS:
			var plan: ChunkPlan = generator.generate(coord, deck)
			var expected: int = 0
			for slab: int in [deck, deck - 1]:
				var entries: Array[Dictionary] = generator.slab_links(coord, slab)
				if not entries.is_empty() and entries[0]["template"]["link"] != "shaft":
					expected += 1
			if _link_rooms(plan, LOWER).size() + _link_rooms(plan, UPPER).size() != expected:
				return "%s %d 連通件不見了" % [coord, deck]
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
				return "%s %d 只連通 %d 格" % [coord, deck, seen.size()]
			for opening: Vector3i in plan.openings:
				if not plan.rooms[plan.room_at(opening.x, opening.y)].sockets.has(opening):
					return "%s %d 開口不在 socket 上" % [coord, deck]
			if deck == 0 and (plan.passage_room >= 0) != (flat.generate(coord).passage_room >= 0):
				return "%s 通道的有無和平面世界不同" % coord
			if plan.passage_room < 0:
				continue
			var passage: ChunkPlan.PlacedRoom = plan.rooms[plan.passage_room]
			if not passage.has_tag("passage"):
				return "%s %d passage_room 指到 %s" % [coord, deck, passage.template["id"]]
			for room: ChunkPlan.PlacedRoom in plan.rooms:
				if room.link_side != 0 and passage.rect.grow(1).intersects(room.rect):
					return "%s %d 通道貼著連通件" % [coord, deck]
	return ""


func test_every_deck_has_passages_and_matching_borders() -> String:
	var generator: MapGenerator = _generator({"link_rate": 1.0})
	var size: int = int(LevelData.level("L0")["passage_region"])
	var differs: bool = false
	for deck: int in DECKS:
		for region: Vector2i in [Vector2i(0, 0), Vector2i(-2, 1)]:
			if generator.generate(generator.passage_chunk_for(region * size, deck), deck).passage_room < 0:
				return "第 %d 層的區域 %s 沒有通道" % [deck, region]
		for coord: Vector2i in _coords().slice(0, 12):
			var here: ChunkPlan = generator.generate(coord, deck)
			var east: ChunkPlan = generator.generate(coord + Vector2i(1, 0), deck)
			var south: ChunkPlan = generator.generate(coord + Vector2i(0, 1), deck)
			for k: int in SIZE:
				if here.openings.has(Vector3i(SIZE - 1, k, MapGenerator.E)) != east.openings.has(Vector3i(0, k, MapGenerator.W)):
					return "%s 第 %d 層東側不一致" % [coord, deck]
				if here.openings.has(Vector3i(k, SIZE - 1, MapGenerator.S)) != south.openings.has(Vector3i(k, 0, MapGenerator.N)):
					return "%s 第 %d 層南側不一致" % [coord, deck]
			if deck != 0 and here.openings != generator.generate(coord).openings:
				differs = true
	return "" if differs else "各層長得一樣"


func test_exit_and_clues_stay_on_deck_zero() -> String:
	var escape: EscapePlan = EscapePlan.new()
	escape.level_id = "L0"
	escape.chunk = Vector2i(7, -5)
	escape.kind = "door"
	escape.clue_by_level = {"L0": "world"}
	# 連通件放滿，通道仍要放得進去
	var generator: MapGenerator = _generator({"link_rate": 1.0}, escape)
	for i: int in 9:
		var offset: Vector2i = Vector2i(i % 3 - 1, i / 3 - 1)
		var plan: ChunkPlan = generator.generate(escape.chunk + offset)
		if offset == Vector2i.ZERO and (plan.passage_to != "ESCAPE" or plan.passage_kind != "door" or plan.passage_room < 0):
			return "0 層沒有真正出口"
		if offset != Vector2i.ZERO and (plan.passage_to != "L0" or plan.passage_kind == "door" or plan.passage_room < 0):
			return "0 層的假出口錯誤：%s" % offset
		for deck: int in [-1, 1]:
			if generator.generate(escape.chunk + offset, deck).passage_to == "ESCAPE":
				return "第 %d 層不該有真正出口" % deck
	var host: Vector2i = generator.clue_chunk_for(Vector2i(20, 20))
	var ground: ChunkPlan = generator.generate(host)
	if ground.clue != "world" or ground.clue_room < 0:
		return "0 層沒有線索"
	if ground.clue_room == ground.passage_room or ground.rooms[ground.clue_room].link_side != 0:
		return "線索放在通道或連通件上"
	return "" if generator.generate(host, 1).clue.is_empty() else "其他層不該有線索"


func test_tall_rooms_only_on_the_top_deck() -> String:
	var generator: MapGenerator = _generator()
	var endless: MapGenerator = _generator({"min": null, "max": null})
	var found: Dictionary = {}
	for coord: Vector2i in _coords():
		for deck: int in DECKS:
			for plan: ChunkPlan in [generator.generate(coord, deck), endless.generate(coord, deck)]:
				for room: ChunkPlan.PlacedRoom in plan.rooms:
					if room.template.get("height_scale", 1.0) > 1.0:
						found[deck] = true
			if endless.generate(coord, deck).rooms.any(func(room: ChunkPlan.PlacedRoom) -> bool: return room.template.get("height_scale", 1.0) > 1.0):
				return "層數無限的世界出現挑高房"
	return "" if found.keys() == [1] else "挑高房出現在 %s" % [found.keys()]


func test_deck_height_helpers() -> String:
	var level: Dictionary = _level()
	if LevelData.deck_y(-1, level) != -4.8 or LevelData.deck_y(1, level) != 4.8:
		return "deck_y 錯誤"
	# [y, 層]：下沉區底部仍是本層、下層天花板附近仍是下層、超出範圍夾住
	for case: Array in [[0.0, 0], [-1.0, 0], [-1.2, -1], [-4.8, -1], [-5.8, -1], [-1.3, -1], [3.6, 0], [4.8, 1], [3.8, 1], [40.0, 1], [-40.0, -1]]:
		if LevelData.deck_at(case[0], level) != case[1]:
			return "deck_at(%s) = %d，應為 %d" % [case[0], LevelData.deck_at(case[0], level), case[1]]
	var endless: Dictionary = _level({"min": null, "max": null})
	if LevelData.deck_at(48.0, endless) != 10 or LevelData.deck_at(-48.0, endless) != -10:
		return "無限層的 deck_at 錯誤"
	var flat: Dictionary = LevelData.level("L0")
	return "" if LevelData.deck_at(30.0, flat) == 0 and LevelData.deck_y(3, flat) == 0.0 else "沒有 decks 時應為 0"
