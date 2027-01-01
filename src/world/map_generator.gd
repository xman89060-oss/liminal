class_name MapGenerator
extends RefCounted
## 由 (world_seed, 樓層, chunk 座標) 產生 ChunkPlan。演算法說明見 docs/worldgen.md。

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
const BIG_ROOM_AREA: int = 6
const BIG_ROOM_TRIES: int = 30
const PLACE_TRIES: int = 6
## 長視線以這麼多格為一段決定有無，太長的直線反而假。
const VISTA_SEGMENT: int = 24
const ROW: int = 0
const COLUMN: int = 1
const VISTA_CACHE_LIMIT: int = 2048

var _world_seed: int
var _level: Dictionary
var _rooms: Array
var _filler: Dictionary
var _passages: Array = []
var _escape: EscapePlan
## Vector3i(axis, line, segment) -> bool。結果只由鍵決定，清掉重算也一樣。
var _vistas: Dictionary = {}


func _init(world_seed: int, level: Dictionary, rooms: Array, escape: EscapePlan = null) -> void:
	_world_seed = world_seed
	_level = level
	_escape = escape
	_rooms = []
	for room: Dictionary in rooms:
		var tags: Array = room.get("tags", [])
		if "passage" in tags:
			_passages.append(room)
			continue
		if "filler" in tags:
			_filler = room
		_rooms.append(room)


func generate(coord: Vector2i) -> ChunkPlan:
	var random: RandomNumberGenerator = _rng(["chunk", coord.x, coord.y])
	var plan: ChunkPlan = ChunkPlan.new()
	plan.coord = coord
	plan.zone = zone_at(coord)
	plan.cells.resize(SIZE * SIZE)
	plan.cells.fill(-1)
	var border: Dictionary = _border_openings(coord)
	_place_passage(plan, border, random)
	_place_rooms(plan, border, random)
	_connect(plan, random)
	_open_vistas(plan)
	plan.openings.merge(border)
	_place_clue(plan, random)
	return plan


## 區域以抖動格點的最近點決定，邊界自然不規則。
func zone_at(coord: Vector2i) -> Dictionary:
	var zones: Array = _level["zones"]
	var home: Vector2i = Vector2i(floori(float(coord.x) / ZONE_SPACING), floori(float(coord.y) / ZONE_SPACING))
	var best: int = -1
	var best_random: RandomNumberGenerator = null
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var node: Vector2i = home + Vector2i(dx, dz)
			var random: RandomNumberGenerator = _rng(["zone", node.x, node.y])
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
func passage_chunk_for(coord: Vector2i) -> Vector2i:
	return _region_pick("passage", coord, int(_level["passage_region"]))


func clue_chunk_for(coord: Vector2i) -> Vector2i:
	return _region_pick("clue", coord, CLUE_REGION)


## 從某條通道進入 to 樓層時的落點。由通道座標決定，所以同伴走同一條通道會到同一處。
func arrival_chunk(from: Vector2i, to: String) -> Vector2i:
	var random: RandomNumberGenerator = _rng(["arrival", from.x, from.y, to])
	return Vector2i(random.randi_range(-ARRIVAL_RANGE, ARRIVAL_RANGE), random.randi_range(-ARRIVAL_RANGE, ARRIVAL_RANGE))


func _region_pick(purpose: String, coord: Vector2i, size: int) -> Vector2i:
	var region: Vector2i = Vector2i(floori(float(coord.x) / size), floori(float(coord.y) / size))
	var random: RandomNumberGenerator = _rng([purpose, region.x, region.y])
	while true:
		var pick: Vector2i = region * size + Vector2i(random.randi_range(0, size - 1), random.randi_range(0, size - 1))
		if maxi(absi(pick.x), absi(pick.y)) > 1:
			return pick
	return Vector2i.ZERO


## 第 line 條格線（ROW 為東西向、COLUMN 為南北向，以整個世界的 cell 編號計）
## 在第 along 格附近是否是長視線。只看世界座標，所以跨 chunk 的兩側一致。
func is_vista(axis: int, line: int, along: int) -> bool:
	var rate: float = _level.get("vista_rate", 0.0)
	if rate <= 0.0:
		return false
	# 每個 chunk 要問幾百次，建亂數很貴，同一段只算一次
	var key: Vector3i = Vector3i(axis, line, floori(float(along) / VISTA_SEGMENT))
	if not _vistas.has(key):
		if _vistas.size() >= VISTA_CACHE_LIMIT:
			_vistas.clear()
		_vistas[key] = _rng(["vista", key.x, key.y, key.z]).randf() < rate
	return _vistas[key]


## 把長視線經過的房間交界打開，並清掉線上的房內障礙物。
func _open_vistas(plan: ChunkPlan) -> void:
	var origin: Vector2i = plan.coord * SIZE
	for axis: int in [ROW, COLUMN]:
		var step: Vector2i = Vector2i.RIGHT if axis == ROW else Vector2i.DOWN
		var dir: int = E if axis == ROW else S
		for line: int in SIZE:
			for i: int in SIZE:
				var cell: Vector2i = Vector2i(i, line) if axis == ROW else Vector2i(line, i)
				var world: Vector2i = origin + cell
				var along: int = world.x if axis == ROW else world.y
				if not is_vista(axis, world.y if axis == ROW else world.x, along):
					continue
				var index: int = plan.room_at(cell.x, cell.y)
				var lines: PackedInt32Array = plan.rooms[index].clear_rows if axis == ROW else plan.rooms[index].clear_columns
				if not line in lines:
					lines.append(line)
					if axis == ROW:
						plan.rooms[index].clear_rows = lines
					else:
						plan.rooms[index].clear_columns = lines
				if i + 1 < SIZE:
					_open_vista_edge(plan, Vector3i(cell.x, cell.y, dir), cell + step)


## 兩側都有 socket 才打開；門維持原樣，其餘一律用 open，一層層的門框才看得出深度。
func _open_vista_edge(plan: ChunkPlan, socket: Vector3i, next: Vector2i) -> void:
	var index: int = plan.room_at(socket.x, socket.y)
	var other: int = plan.room_at(next.x, next.y)
	var twin: Vector3i = Vector3i(next.x, next.y, (socket.z + 2) % 4)
	if index == other or not plan.rooms[index].sockets.has(socket) or not plan.rooms[other].sockets.has(twin):
		return
	if "door" in [plan.rooms[index].sockets[socket], plan.rooms[other].sockets[twin]]:
		_open(plan, socket)
		return
	plan.openings[socket] = "open"
	plan.openings[twin] = "open"


func _rng(parts: Array) -> RandomNumberGenerator:
	var key: Array = [_world_seed, _level["id"]]
	key.append_array(parts)
	return MapRandom.rng(key)


func _border_openings(coord: Vector2i) -> Dictionary:
	var result: Dictionary = {}
	var type: String = _level["border_type"]
	for i: int in _edge_positions("V", coord):
		result[Vector3i(0, i, W)] = type
	for i: int in _edge_positions("V", coord + Vector2i(1, 0)):
		result[Vector3i(SIZE - 1, i, E)] = type
	for i: int in _edge_positions("H", coord):
		result[Vector3i(i, 0, N)] = type
	for i: int in _edge_positions("H", coord + Vector2i(0, 1)):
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
func _edge_positions(axis: String, edge: Vector2i) -> Array:
	var random: RandomNumberGenerator = _rng(["edge", axis, edge.x, edge.y])
	var limits: Array = _level["border_openings"]
	var count: int = random.randi_range(int(limits[0]), int(limits[1]))
	return MapRandom.shuffled(range(SIZE), random).slice(0, count)


func _place_passage(plan: ChunkPlan, border: Dictionary, random: RandomNumberGenerator) -> void:
	if not _choose_passage(plan, random):
		return
	var template: Dictionary = _passages[random.randi_range(0, _passages.size() - 1)]
	# 通道房間限制在內部，不碰 chunk 邊緣，因此不會擋住邊界開口，socket 也必定朝內。
	var turn: int = random.randi_range(0, 3)
	var size: Vector2i = _turned_size(template, turn)
	var pos: Vector2i = Vector2i(random.randi_range(1, SIZE - 1 - size.x), random.randi_range(1, SIZE - 1 - size.y))
	_try_place(plan, border, template, turn, pos, random)
	plan.passage_room = 0


## 決定目的地與外觀；本 chunk 沒有通道時回傳 false。
func _choose_passage(plan: ChunkPlan, random: RandomNumberGenerator) -> bool:
	plan.passage_kind = EscapePlan.KINDS[random.randi_range(0, EscapePlan.KINDS.size() - 1)]
	if _escape != null and _escape.level_id == _level["id"]:
		var gap: Vector2i = (plan.coord - _escape.chunk).abs()
		if gap == Vector2i.ZERO:
			plan.passage_to = "ESCAPE"
			plan.passage_kind = _escape.kind
			return true
		if maxi(gap.x, gap.y) == 1:
			# 真正出口周圍全是外觀不同的假出口，會把人送回起點世界。
			plan.passage_to = START_LEVEL
			if plan.passage_kind == _escape.kind:
				plan.passage_kind = EscapePlan.KINDS[(EscapePlan.KINDS.find(_escape.kind) + 1) % EscapePlan.KINDS.size()]
			return true
	var near_start: bool = maxi(absi(plan.coord.x), absi(plan.coord.y)) <= 1
	var chance: bool = random.randf() < float(_level["passage_rate"]) and not near_start
	if not chance and passage_chunk_for(plan.coord) != plan.coord:
		plan.passage_kind = ""
		return false
	var weights: PackedFloat32Array = []
	for target: Dictionary in _level["passages"]:
		weights.append(target["weight"])
	plan.passage_to = _level["passages"][MapRandom.weighted(weights, random)]["to"]
	return true


## 線索掛在一般房間上，優先選地標。
func _place_clue(plan: ChunkPlan, random: RandomNumberGenerator) -> void:
	if _escape == null or not _escape.clue_by_level.has(_level["id"]) or clue_chunk_for(plan.coord) != plan.coord:
		return
	var best: Array[int] = []
	var other: Array[int] = []
	for i: int in plan.rooms.size():
		if i == plan.passage_room:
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


func _place_rooms(plan: ChunkPlan, border: Dictionary, random: RandomNumberGenerator) -> void:
	var bias: Dictionary = plan.zone.get("bias", {})
	var all: PackedFloat32Array = []
	var big: PackedFloat32Array = []
	for room: Dictionary in _rooms:
		var weight: float = room.get("weight", 10)
		for tag: String in room.get("tags", []):
			weight *= float(bias.get(tag, 1.0))
		all.append(weight)
		big.append(weight if room["footprint"][0] * room["footprint"][1] >= BIG_ROOM_AREA else 0.0)
	# 先隨機放大房間當骨架，再依序補滿，避免大房間沒有空間。
	for i: int in BIG_ROOM_TRIES:
		var index: int = MapRandom.weighted(big, random)
		if index < 0:
			break
		_try_place(plan, border, _rooms[index], _pick_turn(_rooms[index], random), Vector2i(random.randi_range(0, SIZE - 1), random.randi_range(0, SIZE - 1)), random)
	for z: int in SIZE:
		for x: int in SIZE:
			if plan.room_at(x, z) >= 0:
				continue
			var placed: bool = false
			for i: int in PLACE_TRIES:
				var room: Dictionary = _rooms[MapRandom.weighted(all, random)]
				if _try_place(plan, border, room, _pick_turn(room, random), Vector2i(x, z), random):
					placed = true
					break
			if not placed:
				_try_place(plan, border, _filler, 0, Vector2i(x, z), random)


func _pick_turn(room: Dictionary, random: RandomNumberGenerator) -> int:
	return random.randi_range(0, 3) if room.get("rotatable", true) else 0


func _turned_size(room: Dictionary, turn: int) -> Vector2i:
	var size: Vector2i = Vector2i(int(room["footprint"][0]), int(room["footprint"][1]))
	return size if turn % 2 == 0 else Vector2i(size.y, size.x)


func _try_place(plan: ChunkPlan, border: Dictionary, template: Dictionary, turn: int, pos: Vector2i, random: RandomNumberGenerator) -> bool:
	var rect: Rect2i = Rect2i(pos, _turned_size(template, turn))
	if rect.end.x > SIZE or rect.end.y > SIZE:
		return false
	for z: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			if plan.room_at(x, z) >= 0:
				return false
	var sockets: Dictionary = _turned_sockets(template, turn, pos)
	for opening: Vector3i in border:
		if rect.has_point(Vector2i(opening.x, opening.y)) and sockets.get(opening, "door") == "door":
			return false
	var placed: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	placed.template = template
	placed.rotation = turn
	placed.rect = rect
	placed.sockets = sockets
	placed.seed = random.randi()
	for z: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			plan.cells[z * SIZE + x] = plan.rooms.size()
	plan.rooms.append(placed)
	return true


## 每轉一次為順時針 90°：(x, z) -> (depth - 1 - z, x)，方向 +1。
func _turned_sockets(template: Dictionary, turn: int, pos: Vector2i) -> Dictionary:
	var result: Dictionary = {}
	for raw: String in template["sockets"]:
		var parts: PackedStringArray = raw.split(",")
		var cell: Vector2i = Vector2i(parts[0].to_int(), parts[1].to_int())
		var depth: int = int(template["footprint"][1])
		var width: int = int(template["footprint"][0])
		for i: int in turn:
			cell = Vector2i(depth - 1 - cell.y, cell.x)
			var held: int = depth
			depth = width
			width = held
		result[Vector3i(pos.x + cell.x, pos.y + cell.y, (DIR_INDEX[parts[2]] + turn) % 4)] = parts[3] if parts.size() == 4 else "open"
	return result


func _connect(plan: ChunkPlan, random: RandomNumberGenerator) -> void:
	while true:
		var links: Dictionary = _candidate_links(plan)
		var parent: PackedInt32Array = PackedInt32Array(range(plan.rooms.size()))
		var tree: Array[Vector3i] = []
		var spare: Array[Vector3i] = []
		for pair: Vector2i in MapRandom.shuffled(links.keys(), random):
			var options: Array = links[pair]
			var pick: Vector3i = options[random.randi_range(0, options.size() - 1)]
			var a: int = _root(parent, pair.x)
			var b: int = _root(parent, pair.y)
			if a == b:
				spare.append(pick)
			else:
				parent[a] = b
				tree.append(pick)
			for option: Vector3i in options:
				if option != pick:
					spare.append(option)
		if tree.size() == plan.rooms.size() - 1:
			for link: Vector3i in tree:
				_open(plan, link)
			for link: Vector3i in spare:
				if random.randf() < _level["loop_rate"]:
					_open(plan, link)
			return
		_repair(plan, parent, random)


## 相鄰房間兩側都有 socket 的位置。只看東、南方向，避免重複。
func _candidate_links(plan: ChunkPlan) -> Dictionary:
	var links: Dictionary = {}
	for index: int in plan.rooms.size():
		for socket: Vector3i in plan.rooms[index].sockets:
			if socket.z != E and socket.z != S:
				continue
			var next: Vector2i = Vector2i(socket.x, socket.y) + STEP[socket.z]
			if next.x >= SIZE or next.y >= SIZE:
				continue
			var other: int = plan.room_at(next.x, next.y)
			if not plan.rooms[other].sockets.has(Vector3i(next.x, next.y, (socket.z + 2) % 4)):
				continue
			var pair: Vector2i = Vector2i(mini(index, other), maxi(index, other))
			if not links.has(pair):
				links[pair] = []
			links[pair].append(socket)
	return links


func _open(plan: ChunkPlan, socket: Vector3i) -> void:
	var next: Vector2i = Vector2i(socket.x, socket.y) + STEP[socket.z]
	var twin: Vector3i = Vector3i(next.x, next.y, (socket.z + 2) % 4)
	var a: String = plan.rooms[plan.room_at(socket.x, socket.y)].sockets[socket]
	var b: String = plan.rooms[plan.room_at(next.x, next.y)].sockets[twin]
	var type: String = a if a == b else ("door" if "door" in [a, b] else "open")
	plan.openings[socket] = type
	plan.openings[twin] = type


## 把主體以外的房間與其鄰居換成 filler。每次至少減少一間非 filler，因此必定結束。
func _repair(plan: ChunkPlan, parent: PackedInt32Array, random: RandomNumberGenerator) -> void:
	var sizes: Dictionary = {}
	for i: int in plan.rooms.size():
		var root: int = _root(parent, i)
		sizes[root] = int(sizes.get(root, 0)) + 1
	var main: int = -1
	for root: int in sizes:
		if main < 0 or sizes[root] > sizes[main]:
			main = root
	var replace: Dictionary = {}
	for z: int in SIZE:
		for x: int in SIZE:
			var index: int = plan.room_at(x, z)
			if _root(parent, index) == main:
				continue
			replace[index] = true
			for step: Vector2i in STEP:
				var next: Vector2i = Vector2i(x, z) + step
				if next.x >= 0 and next.y >= 0 and next.x < SIZE and next.y < SIZE:
					replace[plan.room_at(next.x, next.y)] = true
	var old: Array[ChunkPlan.PlacedRoom] = plan.rooms
	plan.rooms = []
	plan.cells.fill(-1)
	for index: int in old.size():
		var room: ChunkPlan.PlacedRoom = old[index]
		if not replace.has(index) or index == plan.passage_room:
			_try_place(plan, {}, room.template, room.rotation, room.rect.position, random)
	for z: int in SIZE:
		for x: int in SIZE:
			if plan.room_at(x, z) < 0:
				_try_place(plan, {}, _filler, 0, Vector2i(x, z), random)


func _root(parent: PackedInt32Array, index: int) -> int:
	while parent[index] != index:
		index = parent[index]
	return index
