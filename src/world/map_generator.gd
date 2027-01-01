class_name MapGenerator
extends RefCounted
## 由 (world_seed, 樓層, chunk 座標, 層) 產生 ChunkPlan。演算法說明見 docs/worldgen.md 與 docs/vertical.md。
## 層（deck）是同一個世界裡的上下樓層；0 層的亂數 key 不帶層，沒有 decks 的世界因此與原本相同。

const SIZE: int = 16
const N: int = 0
const E: int = 1
const S: int = 2
const W: int = 3
const STEP: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const DIR_INDEX: Dictionary = {"N": N, "E": E, "S": S, "W": W}
const START_LEVEL: String = "L0"
const CLUE_REGION: int = 6
const ARRIVAL_RANGE: int = 24
const ZONE_SPACING: int = 4
const ROW: int = 0
const COLUMN: int = 1

var _world_seed: int
var _level: Dictionary
var _placer: RoomPlacer
var _passages: PassagePicker
var _escape: EscapePlan
var _links: DeckLinks
var _vistas: VistaLines


func _init(world_seed: int, level: Dictionary, rooms: Array, escape: EscapePlan = null) -> void:
	_world_seed = world_seed
	_level = level
	_escape = escape
	_links = DeckLinks.new(world_seed, level, rooms)
	_vistas = VistaLines.new(world_seed, level)
	var general: Array = []
	var filler: Dictionary = {}
	var passages: Array = []
	for room: Dictionary in rooms:
		# 連通件由 DeckLinks 指定位置，不參與一般放置
		if room.has("link"):
			continue
		var tags: Array = room.get("tags", [])
		if "passage" in tags:
			passages.append(room)
			continue
		if "filler" in tags:
			filler = room
		general.append(room)
	_placer = RoomPlacer.new(general, filler, _links)
	_passages = PassagePicker.new(level, passages, escape)


func generate(coord: Vector2i, deck: int = 0) -> ChunkPlan:
	var random: RandomNumberGenerator = _rng(["chunk", coord.x, coord.y], deck)
	var plan: ChunkPlan = ChunkPlan.new()
	plan.coord = coord
	plan.deck = deck
	plan.zone = zone_at(coord, deck)
	plan.cells.resize(SIZE * SIZE)
	plan.cells.fill(-1)
	var border: Dictionary = _border_openings(coord, deck)
	_links.place(plan)
	_place_passage(plan, border, random)
	_placer.fill(plan, border, random)
	_connect(plan, random)
	_vistas.open(plan)
	plan.openings.merge(border)
	_place_clue(plan, random)
	return plan


## 樓板 slab（slab 層與 slab + 1 層之間）在這個 chunk 的開口：
## [{"template": Dictionary, "turn": int, "rect": Rect2i}]，深井貫穿每一片樓板。
func slab_links(coord: Vector2i, slab: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _links.has_slab(slab):
		return out
	var entry: Dictionary = _links.shaft(coord)
	if entry.is_empty():
		entry = _links.slab_link(coord, slab)
	if not entry.is_empty():
		out.append({"template": entry["template"], "turn": entry["turn"], "rect": entry["rect"]})
	return out


## 該座標所屬 link_region 中，每一片樓板都有雙向連通件的 chunk。只在多層世界有意義。
func link_chunk_for(coord: Vector2i) -> Vector2i:
	return _links.link_chunk_for(coord)


## 區域以抖動格點的最近點決定，邊界自然不規則。
func zone_at(coord: Vector2i, deck: int = 0) -> Dictionary:
	var zones: Array = _level["zones"]
	var home: Vector2i = Vector2i(floori(float(coord.x) / ZONE_SPACING), floori(float(coord.y) / ZONE_SPACING))
	var best: int = -1
	var best_random: RandomNumberGenerator = null
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var node: Vector2i = home + Vector2i(dx, dz)
			var random: RandomNumberGenerator = _rng(["zone", node.x, node.y], deck)
			var point: Vector2i = node * ZONE_SPACING + Vector2i(random.randi_range(0, ZONE_SPACING - 1), random.randi_range(0, ZONE_SPACING - 1))
			var distance: int = (point - coord).length_squared()
			if best < 0 or distance < best:
				best = distance
				best_random = random
	var weights: PackedFloat32Array = []
	for zone: Dictionary in zones:
		weights.append(zone["weight"])
	return zones[MapRandom.weighted(weights, best_random)]


## 該座標所屬 passage_region 中，必定有通道的 chunk。起點周圍 1 格內不放通道。
func passage_chunk_for(coord: Vector2i, deck: int = 0) -> Vector2i:
	return _region_pick("passage", coord, int(_level["passage_region"]), deck)


func clue_chunk_for(coord: Vector2i) -> Vector2i:
	return _region_pick("clue", coord, CLUE_REGION)


## 從某條通道進入 to 樓層時的落點。由通道座標決定，所以同伴走同一條通道會到同一處。
func arrival_chunk(from: Vector2i, to: String) -> Vector2i:
	var random: RandomNumberGenerator = _rng(["arrival", from.x, from.y, to])
	return Vector2i(random.randi_range(-ARRIVAL_RANGE, ARRIVAL_RANGE), random.randi_range(-ARRIVAL_RANGE, ARRIVAL_RANGE))


func _region_pick(purpose: String, coord: Vector2i, size: int, deck: int = 0) -> Vector2i:
	var region: Vector2i = Vector2i(floori(float(coord.x) / size), floori(float(coord.y) / size))
	var random: RandomNumberGenerator = _rng([purpose, region.x, region.y], deck)
	while true:
		var pick: Vector2i = region * size + Vector2i(random.randi_range(0, size - 1), random.randi_range(0, size - 1))
		if maxi(absi(pick.x), absi(pick.y)) > 1:
			return pick
	return Vector2i.ZERO


## 第 line 條格線（ROW 為東西向、COLUMN 為南北向，以整個世界的 cell 編號計）
## 在第 along 格附近是否是長視線。
func is_vista(axis: int, line: int, along: int) -> bool:
	return _vistas.has_line(axis, line, along)


## deck 不是 0 時 key 後面加層；長視線各層共用，不傳 deck。
func _rng(parts: Array, deck: int = 0) -> RandomNumberGenerator:
	var key: Array = [_world_seed, _level["id"]]
	key.append_array(parts)
	if deck != 0:
		key.append_array(["d", deck])
	return MapRandom.rng(key)


func _border_openings(coord: Vector2i, deck: int) -> Dictionary:
	var result: Dictionary = {}
	var type: String = _level["border_type"]
	for i: int in _edge_positions("V", coord, deck):
		result[Vector3i(0, i, W)] = type
	for i: int in _edge_positions("V", coord + Vector2i(1, 0), deck):
		result[Vector3i(SIZE - 1, i, E)] = type
	for i: int in _edge_positions("H", coord, deck):
		result[Vector3i(i, 0, N)] = type
	for i: int in _edge_positions("H", coord + Vector2i(0, 1), deck):
		result[Vector3i(i, SIZE - 1, S)] = type
	# 長視線穿過 chunk 邊界處；along 取邊界東側或南側那一格，兩個 chunk 算出同一個值。
	var origin: Vector2i = coord * SIZE
	for i: int in SIZE:
		if is_vista(ROW, origin.y + i, origin.x):
			result[Vector3i(0, i, W)] = type
		if is_vista(ROW, origin.y + i, origin.x + SIZE):
			result[Vector3i(SIZE - 1, i, E)] = type
		if is_vista(COLUMN, origin.x + i, origin.y):
			result[Vector3i(i, 0, N)] = type
		if is_vista(COLUMN, origin.x + i, origin.y + SIZE):
			result[Vector3i(i, SIZE - 1, S)] = type
	return result


## 只依共用邊的座標計算，因此兩側 chunk 必定得到相同結果。
func _edge_positions(axis: String, edge: Vector2i, deck: int) -> Array:
	var random: RandomNumberGenerator = _rng(["edge", axis, edge.x, edge.y], deck)
	var limits: Array = _level["border_openings"]
	var count: int = random.randi_range(int(limits[0]), int(limits[1]))
	return MapRandom.shuffled(range(SIZE), random).slice(0, count)


func _place_passage(plan: ChunkPlan, border: Dictionary, random: RandomNumberGenerator) -> void:
	if not _passages.choose(plan, random, passage_chunk_for(plan.coord, plan.deck) == plan.coord):
		return
	var spot: Dictionary = _passages.pick(plan, random)
	_placer.try_place(plan, border, spot["template"], spot["turn"], spot["pos"], random)
	plan.passage_room = plan.rooms.size() - 1


## 線索掛在 0 層的一般房間上，優先選地標。
func _place_clue(plan: ChunkPlan, random: RandomNumberGenerator) -> void:
	if plan.deck != 0 or _escape == null or not _escape.clue_by_level.has(_level["id"]) or clue_chunk_for(plan.coord) != plan.coord:
		return
	var best: Array[int] = []
	var other: Array[int] = []
	for i: int in plan.rooms.size():
		if i == plan.passage_room or plan.rooms[i].link_side != 0:
			continue
		if plan.rooms[i].has_tag("landmark"):
			best.append(i)
		elif not plan.rooms[i].has_tag("filler"):
			other.append(i)
	var pool: Array[int] = other if best.is_empty() else best
	if pool.is_empty():
		pool.append(plan.rooms.size() - 1)
	plan.clue_room = pool[random.randi_range(0, pool.size() - 1)]
	plan.clue = _escape.clue_by_level[_level["id"]]


func _connect(plan: ChunkPlan, random: RandomNumberGenerator) -> void:
	while true:
		var parent: PackedInt32Array = RoomConnector.link(plan, _level["loop_rate"], random)
		if parent.is_empty():
			return
		_placer.repair(plan, parent, random)
