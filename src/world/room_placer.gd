class_name RoomPlacer
extends RefCounted
## 把房間模板放進 chunk 的格子裡，以及連不通時的修復。

const BIG_ROOM_AREA: int = 6
const BIG_ROOM_TRIES: int = 30
const PLACE_TRIES: int = 6

## 一般房間（不含通道、連通件）
var _rooms: Array
var _filler: Dictionary
var _links: DeckLinks


func _init(rooms: Array, filler: Dictionary, links: DeckLinks) -> void:
	_rooms = rooms
	_filler = filler
	_links = links


## 用一般房間把 plan 剩下的格子補滿。
func fill(plan: ChunkPlan, border: Dictionary, random: RandomNumberGenerator) -> void:
	var size: int = MapGenerator.SIZE
	var bias: Dictionary = plan.zone.get("bias", {})
	var all: PackedFloat32Array = []
	var big: PackedFloat32Array = []
	for room: Dictionary in _rooms:
		var weight: float = room.get("weight", 10) if _links.fits(room, plan.deck) else 0.0
		for tag: String in room.get("tags", []):
			weight *= float(bias.get(tag, 1.0))
		all.append(weight)
		big.append(weight if room["footprint"][0] * room["footprint"][1] >= BIG_ROOM_AREA else 0.0)
	# 先隨機放大房間當骨架，再依序補滿，避免大房間沒有空間。
	for i: int in BIG_ROOM_TRIES:
		var index: int = MapRandom.weighted(big, random)
		if index < 0:
			break
		try_place(plan, border, _rooms[index], pick_turn(_rooms[index], random), Vector2i(random.randi_range(0, size - 1), random.randi_range(0, size - 1)), random)
	for z: int in size:
		for x: int in size:
			if plan.room_at(x, z) >= 0:
				continue
			var placed: bool = false
			for i: int in PLACE_TRIES:
				var room: Dictionary = _rooms[MapRandom.weighted(all, random)]
				if try_place(plan, border, room, pick_turn(room, random), Vector2i(x, z), random):
					placed = true
					break
			if not placed:
				try_place(plan, border, _filler, 0, Vector2i(x, z), random)


## 超出 chunk、與現有房間重疊或擋住邊界開口時不放，回傳 false。
func try_place(plan: ChunkPlan, border: Dictionary, template: Dictionary, turn: int, pos: Vector2i, random: RandomNumberGenerator) -> bool:
	var rect: Rect2i = Rect2i(pos, turned_size(template, turn))
	if rect.end.x > MapGenerator.SIZE or rect.end.y > MapGenerator.SIZE:
		return false
	for z: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			if plan.room_at(x, z) >= 0:
				return false
	var sockets: Dictionary = turned_sockets(template["sockets"], template["footprint"], turn, pos)
	for opening: Vector3i in border:
		if rect.has_point(Vector2i(opening.x, opening.y)) and sockets.get(opening, "door") == "door":
			return false
	var placed: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	placed.template = template
	placed.rotation = turn
	placed.rect = rect
	placed.sockets = sockets
	placed.seed = random.randi()
	plan.add_room(placed)
	return true


## 把主體以外的房間與其鄰居換成 filler；連通件與通道保留。
## 每次至少減少一間可替換的非 filler 房間，因此必定結束。
## parent 是 RoomConnector.link 回傳的群組。
func repair(plan: ChunkPlan, parent: PackedInt32Array, random: RandomNumberGenerator) -> void:
	var size: int = MapGenerator.SIZE
	var sizes: Dictionary = {}
	for i: int in plan.rooms.size():
		var root: int = RoomConnector.root(parent, i)
		sizes[root] = int(sizes.get(root, 0)) + 1
	var main: int = -1
	for root: int in sizes:
		if main < 0 or sizes[root] > sizes[main]:
			main = root
	var replace: Dictionary = {}
	for z: int in size:
		for x: int in size:
			var index: int = plan.room_at(x, z)
			if RoomConnector.root(parent, index) == main:
				continue
			replace[index] = true
			for step: Vector2i in MapGenerator.STEP:
				var next: Vector2i = Vector2i(x, z) + step
				if next.x >= 0 and next.y >= 0 and next.x < size and next.y < size:
					replace[plan.room_at(next.x, next.y)] = true
	var old: Array[ChunkPlan.PlacedRoom] = plan.rooms
	var passage: int = plan.passage_room
	plan.rooms = []
	plan.cells.fill(-1)
	for index: int in old.size():
		var room: ChunkPlan.PlacedRoom = old[index]
		if room.link_side != ChunkPlan.PlacedRoom.LINK_NONE:
			# 原物件放回：保住 link_side 與兩層共用的 seed
			plan.add_room(room)
		elif index == passage or not replace.has(index):
			try_place(plan, {}, room.template, room.rotation, room.rect.position, random)
			if index == passage:
				plan.passage_room = plan.rooms.size() - 1
	for z: int in size:
		for x: int in size:
			if plan.room_at(x, z) < 0:
				try_place(plan, {}, _filler, 0, Vector2i(x, z), random)


static func pick_turn(room: Dictionary, random: RandomNumberGenerator) -> int:
	return random.randi_range(0, 3) if room.get("rotatable", true) else 0


static func turned_size(room: Dictionary, turn: int) -> Vector2i:
	var size: Vector2i = Vector2i(int(room["footprint"][0]), int(room["footprint"][1]))
	return size if turn % 2 == 0 else Vector2i(size.y, size.x)


## 模板的 socket 字串轉成 chunk 內座標。每轉一次為順時針 90°：(x, z) -> (depth - 1 - z, x)，方向 +1。
static func turned_sockets(sockets: Array, footprint: Array, turn: int, pos: Vector2i) -> Dictionary:
	var result: Dictionary = {}
	for raw: String in sockets:
		var parts: PackedStringArray = raw.split(",")
		var cell: Vector2i = Vector2i(parts[0].to_int(), parts[1].to_int())
		var depth: int = int(footprint[1])
		var width: int = int(footprint[0])
		for i: int in turn:
			cell = Vector2i(depth - 1 - cell.y, cell.x)
			var held: int = depth
			depth = width
			width = held
		result[Vector3i(pos.x + cell.x, pos.y + cell.y, (MapGenerator.DIR_INDEX[parts[2]] + turn) % 4)] = parts[3] if parts.size() == 4 else "open"
	return result
