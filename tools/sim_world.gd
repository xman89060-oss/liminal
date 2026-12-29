extends RefCounted
## 模擬用：一個世界的地圖快取，加上模擬玩家對它的記憶。只用純資料，不建節點。

const SIZE: int = MapGenerator.SIZE
## 看得清楚通道與線索的直線距離（公尺）
const VIEW_METERS: float = 12.0
const PASSAGE_FLAG: int = 1
const CLUE_FLAG: int = 2


## 只留模擬要用的欄位：整份 ChunkPlan 快取起來，長局會耗掉好幾 GB 記憶體。
class Chunk:
	## 每個 cell 可以走的方向（bit 0～3）
	var moves: PackedByteArray = PackedByteArray()
	var flags: PackedByteArray = PackedByteArray()
	var room_of: PackedByteArray = PackedByteArray()
	var rects: Array[Rect2i] = []
	var depths: PackedFloat32Array = PackedFloat32Array()
	var passage_to: String = ""
	var seen: PackedByteArray = PackedByteArray()
	var seen_rooms: PackedByteArray = PackedByteArray()
	var visits: PackedInt32Array = PackedInt32Array()


var generator: MapGenerator
var cell_size: float
var chunks: Dictionary = {}
## chunk 座標 -> 看過的通道房間 cell
var passages: Dictionary = {}
var used: Dictionary = {}
var clue_seen: bool = false


func _init(world_seed: int, id: String) -> void:
	generator = LevelData.generator(world_seed, id)
	cell_size = LevelData.level(id)["cell_size"]


static func chunk_of(at: Vector2i) -> Vector2i:
	return Vector2i((at.x - (at.x & 15)) / SIZE, (at.y - (at.y & 15)) / SIZE)


static func index_of(at: Vector2i) -> int:
	return (at.y & 15) * SIZE + (at.x & 15)


func chunk(coord: Vector2i) -> Chunk:
	var found: Chunk = chunks.get(coord)
	if found != null:
		return found
	var result: Chunk = Chunk.new()
	var plan: ChunkPlan = generator.generate(coord)
	result.passage_to = plan.passage_to
	result.moves.resize(SIZE * SIZE)
	result.flags.resize(SIZE * SIZE)
	result.room_of.resize(SIZE * SIZE)
	result.seen.resize(SIZE * SIZE)
	result.visits.resize(SIZE * SIZE)
	result.seen_rooms.resize(plan.rooms.size())
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		result.rects.append(room.rect)
		result.depths.append(room.template.get("water", 0.0))
	for z: int in SIZE:
		for x: int in SIZE:
			var room: int = plan.room_at(x, z)
			var bits: int = 0
			for direction: int in 4:
				var next: Vector2i = Vector2i(x, z) + MapGenerator.STEP[direction]
				var inside: bool = next.x >= 0 and next.y >= 0 and next.x < SIZE and next.y < SIZE
				if plan.openings.has(Vector3i(x, z, direction)) or (inside and plan.room_at(next.x, next.y) == room):
					bits |= 1 << direction
			result.moves[z * SIZE + x] = bits
			result.room_of[z * SIZE + x] = room
			var flag: int = PASSAGE_FLAG if room == plan.passage_room else 0
			if room == plan.clue_room:
				flag |= CLUE_FLAG
			result.flags[z * SIZE + x] = flag
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		if room.template.get("layout", "empty") == "partitions":
			_add_inner_walls(result, room)
	chunks[coord] = result
	return result


## 房內隔間牆整段擋在兩個 cell 之間；其他障礙物都繞得過去，不影響走法。
func _add_inner_walls(data: Chunk, room: ChunkPlan.PlacedRoom) -> void:
	for wall: Rect2 in RoomLayout.build(room):
		var upright: bool = wall.size.x < wall.size.y
		var side: int = MapGenerator.E if upright else MapGenerator.S
		# 牆後面那一格
		var line: Vector2i = Vector2i(roundi(wall.get_center().x), int(wall.position.y))
		if not upright:
			line = Vector2i(int(wall.position.x), roundi(wall.get_center().y))
		var before: Vector2i = line - MapGenerator.STEP[side]
		data.moves[index_of(before)] &= ~(1 << side)
		data.moves[index_of(line)] &= ~(1 << ((side + 2) % 4))


func can_move(at: Vector2i, direction: int) -> bool:
	return chunk(chunk_of(at)).moves[index_of(at)] & (1 << direction) != 0


func flags(at: Vector2i) -> int:
	return chunk(chunk_of(at)).flags[index_of(at)]


func is_seen(at: Vector2i) -> bool:
	return chunk(chunk_of(at)).seen[index_of(at)] != 0


func visit_count(at: Vector2i) -> int:
	return chunk(chunk_of(at)).visits[index_of(at)]


func visit(at: Vector2i) -> void:
	chunk(chunk_of(at)).visits[index_of(at)] += 1


## 走進這個 cell 所花的秒數（步行）。
func seconds(at: Vector2i) -> float:
	var data: Chunk = chunk(chunk_of(at))
	return cell_size / PlayerMotion.speed(false, data.depths[data.room_of[index_of(at)]])


## 記下從這裡看得到的東西：整個房間，加上四個方向的直線視野。
func look(at: Vector2i) -> void:
	var coord: Vector2i = chunk_of(at)
	var data: Chunk = chunk(coord)
	var room: int = data.room_of[index_of(at)]
	if data.seen_rooms[room] == 0:
		data.seen_rooms[room] = 1
		var rect: Rect2i = data.rects[room]
		for z: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				_mark(coord * SIZE + Vector2i(x, z))
	var reach: int = maxi(1, int(VIEW_METERS / cell_size))
	for direction: int in 4:
		var from: Vector2i = at
		for i: int in reach:
			if not can_move(from, direction):
				break
			from += MapGenerator.STEP[direction]
			_mark(from)


func _mark(at: Vector2i) -> void:
	var data: Chunk = chunk(chunk_of(at))
	var index: int = index_of(at)
	if data.seen[index] != 0:
		return
	data.seen[index] = 1
	if data.flags[index] & PASSAGE_FLAG:
		passages[chunk_of(at)] = at
	if data.flags[index] & CLUE_FLAG:
		clue_seen = true
