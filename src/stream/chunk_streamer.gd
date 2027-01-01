class_name ChunkStreamer
extends Node3D
## 依所有觀察者的位置，分影格生成與卸載 chunk。介面見 docs/interfaces.md。
## 本節點必須放在世界原點：觀察者座標直接當成地圖座標使用。
## chunk 以 Vector3i(x, 層, z) 管理；沒有 decks 的世界只有 0 層。多層的載入規則見 docs/vertical.md「建構與串流」。

signal chunk_ready(coord: Vector2i)

## 最小的 chunk 邊長 40 m，仍遠於任何世界的相機距離（GameWorld.view_distance），載一圈就夠。
const LOAD_RADIUS: int = 1
## 卸載半徑比載入半徑大，在邊界來回走動才不會反覆重建。
const UNLOAD_MARGIN: int = 1
## 相鄰層每個方向、每位觀察者最多載幾個有開口的 chunk
const OPENING_LIMIT: int = 4
## 視線距離 = 霧蓋滿的距離 × 這個倍數，與 GameWorld.view_distance 相同（有測試把關）
const VIEW_MARGIN: float = 1.4
## 已載入的相鄰層 chunk 在距離上多讓這麼多公尺，來回走動才不會一直換
const OPENING_HYSTERESIS: float = 8.0
## 離開連通件房間超過這個距離（公尺），才放掉預載的目標層
const LINK_RETAIN: float = 8.0
## 開口查詢的快取筆數上限
const OPENING_CACHE: int = 4096
## 深井的假樓層，只在觀察者所在層顯示
const SHELL_NAME: String = "DepthShell"
## 載入順位：觀察者所在層 → 換層的目標層 → 相鄰層看得到的開口
const TIER_UNDERFOOT: int = -1
const TIER_OWN: int = 0
const TIER_TARGET: int = 1
const TIER_OPENING: int = 2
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
	## 本層的連通件房間（深井除外），用來判斷觀察者是不是快要換層
	var links: Array[ChunkPlan.PlacedRoom] = []
	## 名為 DepthShell 的節點
	var shells: Array[Node3D] = []


## func(plan, level, look) -> Node3D。測試與 demo 可在 setup() 前換成替身，留空則載入現有模組。
var builders: Array[Callable] = []
## func(level) -> LevelLook。同上。
var look_factory: Callable = Callable()

var _generator: MapGenerator = null
var _level: Dictionary = {}
var _look: Object = null
var _chunk_size: float = 0.0
var _view_distance: float = 0.0
var _chunks: Dictionary = {}  # Vector3i(x, 層, z) -> Chunk
var _viewers: Array[Vector3] = []
## Vector3i(x, 樓板, z) -> 該處開口的範圍（Array[Rect2]，世界公尺）
var _openings: Dictionary = {}
## 觀察者所在的層
var _viewer_decks: Array[int] = []


func setup(world_seed: int, level_id: String) -> void:
	_start(LevelData.level(level_id), LevelData.generator(world_seed, level_id))


## setup() 的本體；測試直接傳入有多層的假世界。
func _start(level: Dictionary, generator: MapGenerator) -> void:
	_clear()
	_level = level
	_generator = generator
	var cell_size: float = _level["cell_size"]
	_chunk_size = MapGenerator.SIZE * cell_size
	var density: float = float(_level.get("theme", {}).get("fog_density", 0.015))
	_view_distance = LevelLook.FOG_REACH / maxf(density, 0.001) * VIEW_MARGIN
	if builders.is_empty():
		builders = default_builders()
	if not look_factory.is_valid():
		look_factory = load_static(LOOK_PATH, "create")
	_look = look_factory.call(_level) if look_factory.is_valid() else null


## positions: peer_id -> Vector3
func set_viewers(positions: Dictionary) -> void:
	_viewers.assign(positions.values())
	_show_shells()


func is_ready_at(position: Vector3) -> bool:
	if _generator == null:
		return false
	var chunk: Chunk = _chunks.get(_key_at(position))
	return chunk != null and chunk.ready


func _process(_delta: float) -> void:
	step()


## 一個影格的工作量：最多卸載一個 chunk，並最多生成一個 ChunkPlan 或執行一個 builder。
## 網頁版沒有執行緒，一次做完會卡住畫面。
func step() -> void:
	if _generator == null:
		return
	var wanted: Dictionary = _wanted()
	var kept: Dictionary = _kept()
	_unload_one(wanted, kept)
	var next: Variant = _next_key(wanted, kept)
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


func _key_at(position: Vector3) -> Vector3i:
	return Vector3i(floori(position.x / _chunk_size), LevelData.deck_at(position.y, _level), floori(position.z / _chunk_size))


## 該載入的 chunk：Vector3i -> 順位（TIER_*）。
func _wanted() -> Dictionary:
	var result: Dictionary = {}
	for position: Vector3 in _viewers:
		var here: Vector3i = _key_at(position)
		_add_square(result, here, here.y, LOAD_RADIUS, TIER_OWN)
		for deck: int in _target_decks(position, 0.0):
			_add_square(result, here, deck, LOAD_RADIUS, TIER_TARGET)
			# 腳下是開口，坡道與樓梯可能由下層建構：讀檔在這裡時要先蓋好下面，站定才不會踩空
			if deck < here.y:
				result[Vector3i(here.x, deck, here.z)] = TIER_UNDERFOOT
		for deck: int in [here.y - 1, here.y + 1]:
			_add_openings(result, position, deck)
	return result


## 不必主動載入、但已經載入就先留著的範圍，在邊界與房門口來回走動才不會反覆重建。
func _kept() -> Dictionary:
	var result: Dictionary = {}
	for position: Vector3 in _viewers:
		var here: Vector3i = _key_at(position)
		var decks: Array[int] = _target_decks(position, LINK_RETAIN)
		decks.append(here.y)
		for deck: int in decks:
			_add_square(result, here, deck, LOAD_RADIUS + UNLOAD_MARGIN, TIER_OWN)
	return result


func _add_square(result: Dictionary, here: Vector3i, deck: int, radius: int, tier: int) -> void:
	for dz: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var key: Vector3i = Vector3i(here.x + dx, deck, here.z + dz)
			result[key] = mini(result.get(key, tier), tier)


## 站在坡道、樓梯或地洞的房間裡（含往外 margin 公尺）時，接下來可能走到或掉到的層。
func _target_decks(position: Vector3, margin: float) -> Array[int]:
	var result: Array[int] = []
	var here: Vector3i = _key_at(position)
	var point: Vector2 = Vector2(position.x, position.z)
	for dz: int in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dx: int in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var chunk: Chunk = _chunks.get(here + Vector3i(dx, 0, dz))
			if chunk == null:
				continue
			for room: ChunkPlan.PlacedRoom in chunk.links:
				if not _room_area(chunk.plan.coord, room.rect).grow(margin).has_point(point):
					continue
				if room.link_side == ChunkPlan.PlacedRoom.LINK_UPPER:
					result.append(here.y - 1)
				elif room.template["link"] != "hole":
					result.append(here.y + 1)
	return result


## chunk 裡以 cell 表示的範圍換成世界公尺（俯視的 x、z）。
func _room_area(coord: Vector2i, rect: Rect2i) -> Rect2:
	var cell_size: float = _level["cell_size"]
	return Rect2(Vector2(coord) * _chunk_size + Vector2(rect.position) * cell_size, Vector2(rect.size) * cell_size)


## 相鄰層只載有開口、而且開口在視線距離內的 chunk：正上下方優先，再取最近的。
func _add_openings(result: Dictionary, position: Vector3, deck: int) -> void:
	if not _level.has("decks"):
		return
	var here: Vector3i = _key_at(position)
	var slab: int = mini(here.y, deck)
	var point: Vector2 = Vector2(position.x, position.z)
	var found: Array = []
	# 視線距離小於一個 chunk（GameWorld 的相機距離），看一圈就夠
	for dz: int in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
		for dx: int in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			var key: Vector3i = Vector3i(here.x + dx, deck, here.z + dz)
			var gap: float = INF
			for area: Rect2 in _openings_at(Vector2i(key.x, key.z), slab):
				gap = minf(gap, point.distance_to(point.clamp(area.position, area.end)))
			if _chunks.has(key):
				gap -= OPENING_HYSTERESIS
			if gap <= _view_distance:
				found.append([0 if dx == 0 and dz == 0 else 1, gap, key])
	found.sort()
	for entry: Array in found.slice(0, OPENING_LIMIT):
		var key: Vector3i = entry[2]
		result[key] = mini(result.get(key, TIER_OPENING), TIER_OPENING)


func _openings_at(coord: Vector2i, slab: int) -> Array:
	var key: Vector3i = Vector3i(coord.x, slab, coord.y)
	if not _openings.has(key):
		if _openings.size() >= OPENING_CACHE:
			_openings.clear()
		var areas: Array = []
		for entry: Dictionary in _generator.slab_links(coord, slab):
			areas.append(_room_area(coord, entry["rect"]))
		_openings[key] = areas
	return _openings[key]


func _unload_one(wanted: Dictionary, kept: Dictionary) -> void:
	for key: Vector3i in _chunks:
		if not wanted.has(key) and not kept.has(key):
			# queue_free 而不是立刻移除：setup() 可能在通道的物理回呼中被呼叫。
			(_chunks[key] as Chunk).node.queue_free()
			_chunks.erase(key)
			return


## 下一個要處理的 chunk：順位最前、離觀察者最近的未完成者；沒有工作時回傳 null。
func _next_key(wanted: Dictionary, kept: Dictionary) -> Variant:
	# 已開工的排在前面，同順位時先做完
	var candidates: Array = _chunks.keys()
	candidates.append_array(wanted.keys())
	var best: Variant = null
	var best_rank: Vector2 = Vector2.INF
	for key: Vector3i in candidates:
		var chunk: Chunk = _chunks.get(key)
		if chunk != null and (chunk.ready or not (wanted.has(key) or kept.has(key))):
			continue
		var center: Vector2 = Vector2(key.x + 0.5, key.z + 0.5) * _chunk_size
		for position: Vector3 in _viewers:
			var here: Vector3i = _key_at(position)
			var rank: Vector2
			if key == here:
				# 腳下的一律最先：站在交界上時，相鄰幾個 chunk 的中心距離相同。
				rank = Vector2(TIER_UNDERFOOT, 0)
			else:
				var tier: int = wanted.get(key, TIER_OWN if key.y == here.y else TIER_OPENING)
				# 正上下方在同順位中最先
				var above: bool = key.x == here.x and key.z == here.z
				rank = Vector2(tier, -1.0 if above else center.distance_squared_to(Vector2(position.x, position.z)))
			if rank < best_rank:
				best_rank = rank
				best = key
	return best


func _advance(key: Vector3i) -> void:
	var chunk: Chunk = _chunks.get(key)
	if chunk == null:
		chunk = Chunk.new()
		chunk.plan = _generator.generate(Vector2i(key.x, key.z), key.y)
		chunk.links.assign(chunk.plan.rooms.filter(func(room: ChunkPlan.PlacedRoom) -> bool:
			return room.link_side == ChunkPlan.PlacedRoom.LINK_LOWER or room.link_side == ChunkPlan.PlacedRoom.LINK_UPPER))
		chunk.node = Node3D.new()
		chunk.node.position = Vector3(key.x * _chunk_size, LevelData.deck_y(key.y, _level), key.z * _chunk_size)
		add_child(chunk.node)
		_chunks[key] = chunk
	else:
		var part: Node3D = builders[chunk.built].call(chunk.plan, _level, _look)
		if part != null:
			_collect_shells(chunk, part)
			chunk.node.add_child(part)
		chunk.built += 1
	if chunk.built >= builders.size():
		chunk.ready = true
		# 放最後：收到訊號的人可能立刻呼叫 setup() 換世界。
		chunk_ready.emit(Vector2i(key.x, key.z))


## 在加進場景前找，避免同名節點被引擎改名，也不會閃現一個影格。
func _collect_shells(chunk: Chunk, part: Node3D) -> void:
	var found: Array[Node] = part.find_children(SHELL_NAME, "Node3D", true, false)
	if part.name == SHELL_NAME:
		found.append(part)
	for node: Node in found:
		var shell: Node3D = node as Node3D
		shell.visible = chunk.plan.deck in _viewer_decks
		chunk.shells.append(shell)


func _show_shells() -> void:
	var decks: Array[int] = []
	for position: Vector3 in _viewers:
		var deck: int = LevelData.deck_at(position.y, _level)
		if not deck in decks:
			decks.append(deck)
	if decks == _viewer_decks:
		return
	_viewer_decks = decks
	for chunk: Chunk in _chunks.values():
		for shell: Node3D in chunk.shells:
			shell.visible = chunk.plan.deck in decks


func _clear() -> void:
	for chunk: Chunk in _chunks.values():
		chunk.node.queue_free()
	_chunks.clear()
	_viewers.clear()
	_openings.clear()
	_viewer_decks.clear()
