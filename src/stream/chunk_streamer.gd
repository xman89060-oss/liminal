class_name ChunkStreamer
extends Node3D
## 依所有觀察者的位置，分影格生成與卸載 chunk。介面見 docs/interfaces.md。
## 本節點必須放在世界原點：觀察者座標直接當成地圖座標使用。

signal chunk_ready(coord: Vector2i)

const LOAD_RADIUS: int = 2
## 卸載半徑比載入半徑大，在邊界來回走動才不會反覆重建。
const UNLOAD_MARGIN: int = 1
## cell 不大於此值的世界 chunk 較小，多載一圈才有相近的可視距離。
const SMALL_CELL: float = 3.0
const LOOK_PATH: String = "res://src/visual/level_look.gd"
const ROOM_PATH: String = "res://src/build3d/room_builder.gd"
const DECORATION_PATHS: Array[String] = [
	"res://src/props/prop_builder.gd",
	"res://src/water/water_builder.gd",
	"res://src/passage/passage_builder.gd",
	"res://src/clue/clue_builder.gd",
]


class Chunk:
	extends RefCounted
	var plan: ChunkPlan
	var node: Node3D
	## 已執行完的 builder 數量
	var built: int = 0
	var ready: bool = false


## func(plan, level, look) -> Node3D。測試與 demo 可在 setup() 前換成替身，留空則載入現有模組。
var builders: Array[Callable] = []
## func(level) -> LevelLook。同上。
var look_factory: Callable = Callable()

var _generator: MapGenerator = null
var _level: Dictionary = {}
var _look: Object = null
var _chunk_size: float = 0.0
var _load_radius: int = LOAD_RADIUS
var _chunks: Dictionary = {}  # Vector2i -> Chunk
var _viewers: Array[Vector3] = []


func setup(world_seed: int, level_id: String) -> void:
	_clear()
	_level = LevelData.level(level_id)
	_generator = LevelData.generator(world_seed, level_id)
	var cell_size: float = _level["cell_size"]
	_chunk_size = MapGenerator.SIZE * cell_size
	_load_radius = LOAD_RADIUS + (1 if cell_size <= SMALL_CELL else 0)
	if builders.is_empty():
		builders = default_builders()
	if not look_factory.is_valid():
		look_factory = load_static(LOOK_PATH, "create")
	_look = look_factory.call(_level) if look_factory.is_valid() else null


## positions: peer_id -> Vector3
func set_viewers(positions: Dictionary) -> void:
	_viewers.assign(positions.values())


func is_ready_at(position: Vector3) -> bool:
	if _generator == null:
		return false
	var chunk: Chunk = _chunks.get(_coord_at(position))
	return chunk != null and chunk.ready


func _process(_delta: float) -> void:
	step()


## 一個影格的工作量：最多卸載一個 chunk，並最多生成一個 ChunkPlan 或執行一個 builder。
## 網頁版沒有執行緒，一次做完會卡住畫面。
func step() -> void:
	if _generator == null:
		return
	var centers: Array[Vector2i] = []
	for position: Vector3 in _viewers:
		centers.append(_coord_at(position))
	_unload_one(centers)
	var next: Variant = _next_coord(centers)
	if next != null:
		_advance(next)


static func default_builders() -> Array[Callable]:
	var result: Array[Callable] = []
	var room: Callable = load_static(ROOM_PATH, "build")
	if room.is_valid():
		result.append(room)
	for path: String in DECORATION_PATHS:
		var decoration: Callable = load_static(path, "build")
		if decoration.is_valid():
			result.append(decoration)
	return result


## 以路徑載入，尚未完成的模組就略過，不會讓本檔編譯失敗。
static func load_static(path: String, method: String) -> Callable:
	if not ResourceLoader.exists(path):
		return Callable()
	return Callable(load(path), method)


func _coord_at(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / _chunk_size), floori(position.z / _chunk_size))


## 與最近觀察者的 Chebyshev 距離（以 chunk 計）。
func _ring(coord: Vector2i, centers: Array[Vector2i]) -> int:
	var best: int = 1 << 30
	for center: Vector2i in centers:
		var gap: Vector2i = (coord - center).abs()
		best = mini(best, maxi(gap.x, gap.y))
	return best


func _unload_one(centers: Array[Vector2i]) -> void:
	for coord: Vector2i in _chunks:
		if _ring(coord, centers) > _load_radius + UNLOAD_MARGIN:
			# queue_free 而不是立刻移除：setup() 可能在通道的物理回呼中被呼叫。
			(_chunks[coord] as Chunk).node.queue_free()
			_chunks.erase(coord)
			return


## 下一個要處理的 chunk：離任一觀察者最近的未完成者；沒有工作時回傳 null。
func _next_coord(centers: Array[Vector2i]) -> Variant:
	var candidates: Array = _chunks.keys()  # 已開工的即使超出載入半徑也要做完
	for center: Vector2i in centers:
		for dz: int in range(-_load_radius, _load_radius + 1):
			for dx: int in range(-_load_radius, _load_radius + 1):
				candidates.append(center + Vector2i(dx, dz))
	var best: Variant = null
	var best_distance: float = INF
	for coord: Vector2i in candidates:
		var chunk: Chunk = _chunks.get(coord)
		if chunk != null and chunk.ready:
			continue
		var center_point: Vector2 = (Vector2(coord) + Vector2(0.5, 0.5)) * _chunk_size
		for position: Vector3 in _viewers:
			# 腳下的一律最先：站在交界上時，相鄰幾個 chunk 的中心距離相同。
			var distance: float = -1.0 if coord == _coord_at(position) else center_point.distance_squared_to(Vector2(position.x, position.z))
			if distance < best_distance:
				best_distance = distance
				best = coord
	return best


func _advance(coord: Vector2i) -> void:
	var chunk: Chunk = _chunks.get(coord)
	if chunk == null:
		chunk = Chunk.new()
		chunk.plan = _generator.generate(coord)
		chunk.node = Node3D.new()
		chunk.node.position = Vector3(coord.x, 0, coord.y) * _chunk_size
		add_child(chunk.node)
		_chunks[coord] = chunk
	else:
		var part: Node3D = builders[chunk.built].call(chunk.plan, _level, _look)
		if part != null:
			chunk.node.add_child(part)
		chunk.built += 1
	if chunk.built >= builders.size():
		chunk.ready = true
		# 放最後：收到訊號的人可能立刻呼叫 setup() 換世界。
		chunk_ready.emit(coord)


func _clear() -> void:
	for chunk: Chunk in _chunks.values():
		chunk.node.queue_free()
	_chunks.clear()
	_viewers.clear()
