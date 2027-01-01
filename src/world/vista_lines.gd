class_name VistaLines
extends RefCounted
## 長視線：依世界座標選出格線，打開線上的房間交界。各層共用，所以亂數 key 不帶層。

## 長視線以這麼多格為一段決定有無，太長的直線反而假。
const SEGMENT: int = 24
const CACHE_LIMIT: int = 2048

var _world_seed: int
var _level_id: String
var _rate: float
## Vector3i(axis, line, segment) -> bool。結果只由鍵決定，清掉重算也一樣。
var _cache: Dictionary = {}


func _init(world_seed: int, level: Dictionary) -> void:
	_world_seed = world_seed
	_level_id = level["id"]
	_rate = level.get("vista_rate", 0.0)


## 參數見 MapGenerator.is_vista。只看世界座標，所以跨 chunk 的兩側一致。
func has_line(axis: int, line: int, along: int) -> bool:
	if _rate <= 0.0:
		return false
	# 每個 chunk 要問幾百次，建亂數很貴，同一段只算一次
	var key: Vector3i = Vector3i(axis, line, floori(float(along) / SEGMENT))
	if not _cache.has(key):
		if _cache.size() >= CACHE_LIMIT:
			_cache.clear()
		_cache[key] = MapRandom.rng([_world_seed, _level_id, "vista", key.x, key.y, key.z]).randf() < _rate
	return _cache[key]


## 把長視線經過的房間交界打開，並清掉線上的房內障礙物。
func open(plan: ChunkPlan) -> void:
	var size: int = MapGenerator.SIZE
	var origin: Vector2i = plan.coord * size
	for axis: int in [MapGenerator.ROW, MapGenerator.COLUMN]:
		var horizontal: bool = axis == MapGenerator.ROW
		var step: Vector2i = Vector2i.RIGHT if horizontal else Vector2i.DOWN
		var dir: int = MapGenerator.E if horizontal else MapGenerator.S
		for line: int in size:
			for i: int in size:
				var cell: Vector2i = Vector2i(i, line) if horizontal else Vector2i(line, i)
				var world: Vector2i = origin + cell
				var along: int = world.x if horizontal else world.y
				if not has_line(axis, world.y if horizontal else world.x, along):
					continue
				var index: int = plan.room_at(cell.x, cell.y)
				var lines: PackedInt32Array = plan.rooms[index].clear_rows if horizontal else plan.rooms[index].clear_columns
				if not line in lines:
					lines.append(line)
					if horizontal:
						plan.rooms[index].clear_rows = lines
					else:
						plan.rooms[index].clear_columns = lines
				if i + 1 < size:
					_open_edge(plan, Vector3i(cell.x, cell.y, dir), cell + step)


## 兩側都有 socket 才打開；門維持原樣，其餘一律用 open，一層層的門框才看得出深度。
func _open_edge(plan: ChunkPlan, socket: Vector3i, next: Vector2i) -> void:
	var index: int = plan.room_at(socket.x, socket.y)
	var other: int = plan.room_at(next.x, next.y)
	var twin: Vector3i = Vector3i(next.x, next.y, (socket.z + 2) % 4)
	if index == other or not plan.rooms[index].sockets.has(socket) or not plan.rooms[other].sockets.has(twin):
		return
	if "door" in [plan.rooms[index].sockets[socket], plan.rooms[other].sockets[twin]]:
		RoomConnector.open(plan, socket)
		return
	plan.openings[socket] = "open"
	plan.openings[twin] = "open"
