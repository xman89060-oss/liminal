extends RefCounted

const SEED: int = 5
## 足以把任何測試情境載完的影格數
const ENOUGH: int = 600

var _calls: int = 0


func _part(plan: ChunkPlan, _level: Dictionary, _look: Object) -> Node3D:
	_calls += 1
	var node: Node3D = Node3D.new()
	node.set_meta("plan", plan)
	return node


func _nothing(_plan: ChunkPlan, _level: Dictionary, _look: Object) -> Node3D:
	_calls += 1
	return null


func _streamer(level_id: String = "L0") -> ChunkStreamer:
	var streamer: ChunkStreamer = ChunkStreamer.new()
	streamer.builders = [_part, _nothing]
	streamer.look_factory = func(_level: Dictionary) -> Object: return null
	streamer.setup(SEED, level_id)
	return streamer


func _size(level_id: String) -> float:
	return MapGenerator.SIZE * float(LevelData.level(level_id)["cell_size"])


func _center(x: int, z: int, level_id: String = "L0") -> Vector3:
	return Vector3(x + 0.5, 0, z + 0.5) * _size(level_id)


func _run(streamer: ChunkStreamer, steps: int = ENOUGH) -> void:
	for i: int in steps:
		streamer.step()


func _ready_coords(streamer: ChunkStreamer, level_id: String = "L0") -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for z: int in range(-8, 9):
		for x: int in range(-8, 30):
			if streamer.is_ready_at(_center(x, z, level_id)):
				result.append(Vector2i(x, z))
	return result


func test_idle_without_setup_or_viewers() -> String:
	var bare: ChunkStreamer = ChunkStreamer.new()
	bare.step()
	var was_ready: bool = bare.is_ready_at(Vector3.ZERO)
	bare.free()
	var streamer: ChunkStreamer = _streamer()
	_run(streamer, 10)
	var children: int = streamer.get_child_count()
	streamer.free()
	if was_ready or children != 0:
		return "沒有觀察者時不應載入任何東西"
	return ""


func test_one_job_per_step() -> String:
	var streamer: ChunkStreamer = _streamer()
	var done: Array[Vector2i] = []
	streamer.chunk_ready.connect(func(coord: Vector2i) -> void: done.append(coord))
	streamer.set_viewers({1: _center(0, 0)})
	# 25 個 chunk，每個 3 件工作（生成＋兩個 builder）
	for i: int in 75:
		var before: int = _calls + streamer.get_child_count()
		var finished: int = done.size()
		streamer.step()
		if _calls + streamer.get_child_count() - before != 1:
			return "第 %d 影格做的工作不是剛好一件" % i
		if done.size() - finished > 1:
			return "第 %d 影格完成超過一個 chunk" % i
		if i < 2 and streamer.is_ready_at(_center(0, 0)):
			return "builder 還沒跑完就回報完成"
		if i == 2 and (done != [Vector2i.ZERO] or not streamer.is_ready_at(_center(0, 0))):
			return "腳下的 chunk 應最先完成：%s" % str(done)
	streamer.free()
	return ""


## 交界上的位置與四個 chunk 中心等距，仍須先完成 is_ready_at 認定的那一塊。
func test_own_chunk_first_on_a_corner() -> String:
	var streamer: ChunkStreamer = _streamer()
	streamer.set_viewers({1: Vector3.ZERO})
	_run(streamer, 3)
	var ready: bool = streamer.is_ready_at(Vector3.ZERO)
	streamer.free()
	return "" if ready else "站在交界上時腳下的 chunk 沒有最先完成"


func test_loads_exactly_the_radius() -> String:
	for entry: Array in [["L0", 2], ["L2", 3]]:
		var id: String = entry[0]
		var radius: int = entry[1]
		var streamer: ChunkStreamer = _streamer(id)
		streamer.set_viewers({1: _center(0, 0, id)})
		_run(streamer)
		var coords: Array[Vector2i] = _ready_coords(streamer, id)
		streamer.free()
		if coords.size() != (radius * 2 + 1) * (radius * 2 + 1):
			return "%s 載入了 %d 個 chunk" % [id, coords.size()]
		for coord: Vector2i in coords:
			if maxi(absi(coord.x), absi(coord.y)) > radius:
				return "%s 載入了半徑外的 %s" % [id, coord]
	return ""


func test_unload_is_delayed_and_gradual() -> String:
	var streamer: ChunkStreamer = _streamer()
	streamer.set_viewers({1: _center(0, 0)})
	_run(streamer)
	streamer.set_viewers({1: _center(1, 0)})
	_run(streamer)
	if _ready_coords(streamer).size() != 30 or not streamer.is_ready_at(_center(-2, 0)):
		return "距離 3 的 chunk 不應卸載"
	streamer.set_viewers({1: _center(2, 0)})
	var count: int = _ready_coords(streamer).size()
	for i: int in 5:
		streamer.step()
		var now: int = _ready_coords(streamer).size()
		if count - now > 1:
			return "一個影格卸載超過一個"
		count = now
	_run(streamer)
	var kept: bool = streamer.is_ready_at(_center(-1, 0))
	var removed: bool = not streamer.is_ready_at(_center(-2, 0))
	var total: int = _ready_coords(streamer).size()
	streamer.free()
	if not kept or not removed or total != 30:
		return "卸載範圍錯誤（共 %d 個）" % total
	return ""


func test_union_of_viewers() -> String:
	var streamer: ChunkStreamer = _streamer()
	streamer.set_viewers({1: _center(0, 0), 2: _center(20, 0)})
	_run(streamer, 6)
	var both_first: bool = streamer.is_ready_at(_center(0, 0)) and streamer.is_ready_at(_center(20, 0))
	_run(streamer)
	var total: int = _ready_coords(streamer).size()
	streamer.free()
	if not both_first:
		return "每位觀察者腳下的 chunk 應先完成"
	if total != 50:
		return "兩位觀察者應載入 50 個，實際 %d" % total
	return ""


func test_chunk_position_and_plan() -> String:
	var streamer: ChunkStreamer = _streamer()
	streamer.set_viewers({1: Vector3(-1, 0, -1)})
	_run(streamer, 3)
	if not streamer.is_ready_at(Vector3(-1, 0, -1)) or streamer.is_ready_at(Vector3(1, 0, 1)):
		return "負座標應落在 chunk (-1, -1)"
	_run(streamer)
	var generator: MapGenerator = LevelData.generator(SEED, "L0")
	for root: Node3D in streamer.get_children():
		var plan: ChunkPlan = root.get_child(0).get_meta("plan")
		if root.position != Vector3(plan.coord.x, 0, plan.coord.y) * _size("L0"):
			return "%s 的位置錯誤" % plan.coord
		var expected: ChunkPlan = generator.generate(plan.coord)
		if plan.openings != expected.openings or plan.cells != expected.cells or plan.passage_to != expected.passage_to:
			return "%s 與直接生成的結果不同" % plan.coord
	streamer.free()
	return ""


func test_started_chunk_is_finished() -> String:
	var streamer: ChunkStreamer = _streamer()
	streamer.set_viewers({1: _center(0, 0)})
	_run(streamer, 1)
	streamer.set_viewers({1: _center(3, 0)})
	_run(streamer)
	var finished: bool = streamer.is_ready_at(_center(0, 0))
	streamer.free()
	return "" if finished else "卸載半徑內做到一半的 chunk 沒有做完"


func test_setup_again_drops_everything() -> String:
	var streamer: ChunkStreamer = _streamer()
	streamer.set_viewers({1: _center(0, 0)})
	_run(streamer)
	var old: Array[Node] = streamer.get_children()
	streamer.setup(SEED, "L1")
	var was_ready: bool = streamer.is_ready_at(Vector3.ZERO)
	for node: Node in old:
		if not node.is_queued_for_deletion():
			return "舊世界的節點沒有釋放"
	_run(streamer, 10)
	var created: int = streamer.get_child_count() - old.size()
	streamer.free()
	if was_ready or created != 0:
		return "換世界後應等新的觀察者位置"
	return ""


func test_load_static() -> String:
	var mix: Callable = ChunkStreamer.load_static("res://src/world/map_random.gd", "mix")
	if not mix.is_valid() or mix.call([1]) != MapRandom.mix([1]):
		return "讀不到現有模組的靜態函式"
	if ChunkStreamer.load_static("res://src/none.gd", "build").is_valid():
		return "不存在的模組應回傳無效 Callable"
	return ""
