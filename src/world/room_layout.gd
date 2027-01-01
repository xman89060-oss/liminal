class_name RoomLayout
extends RefCounted
## 房間內部的障礙物（牆、柱、設備），以 cell 為單位的平面矩形表示。
## 規則：障礙物不可封住 socket，也不可把房間切成不連通的區域。

const WALL: float = 0.05
## 長視線在每格中央拆牆的寬度比例
const LANE: float = 0.6


## 回傳座標以 chunk 為原點。
static func build(room: ChunkPlan.PlacedRoom) -> Array[Rect2]:
	var random: RandomNumberGenerator = MapRandom.rng([room.seed, "layout"])
	var params: Dictionary = room.template.get("params", {})
	var size: Vector2i = room.rect.size
	var out: Array[Rect2] = []
	match room.template.get("layout", "empty"):
		"pillars":
			_pillars(out, size, params)
		"stubs":
			_stubs(out, size, params, random)
		"partitions":
			_partitions(out, size, params, random)
		"aisles":
			_aisles(out, size, params)
		"blocks":
			_blocks(out, size, params, random)
	for i: int in out.size():
		out[i].position += Vector2(room.rect.position)
	# 只拆牆：柱子擋不住視線，家具拆掉整排會讓房間失去樣子
	if room.template.get("layout", "empty") in ["stubs", "partitions"]:
		return out.filter(func(rect: Rect2) -> bool: return not _in_lane(rect, room))
	return out


static func _in_lane(rect: Rect2, room: ChunkPlan.PlacedRoom) -> bool:
	var edge: float = (1.0 - LANE) / 2
	for z: int in room.clear_rows:
		if rect.position.y < z + 1 - edge and rect.end.y > z + edge:
			return true
	for x: int in room.clear_columns:
		if rect.position.x < x + 1 - edge and rect.end.x > x + edge:
			return true
	return false


## 內部格點上的柱子。every：每隔幾格一根；width：柱寬。
static func _pillars(out: Array[Rect2], size: Vector2i, params: Dictionary) -> void:
	var every: int = int(params.get("every", 1))
	var width: float = params.get("width", 0.16)
	for z: int in range(every, size.y, every):
		for x: int in range(every, size.x, every):
			out.append(Rect2(x - width / 2, z - width / 2, width, width))


## 從格點伸出的半截牆，留下看得到但看不完的視線。
static func _stubs(out: Array[Rect2], size: Vector2i, params: Dictionary, random: RandomNumberGenerator) -> void:
	for z: int in range(1, size.y):
		for x: int in range(1, size.x):
			if random.randf() >= float(params.get("density", 0.6)):
				continue
			var length: float = random.randf_range(0.35, 0.7)
			match random.randi_range(0, 3):
				0: out.append(Rect2(x, z - WALL / 2, length, WALL))
				1: out.append(Rect2(x - length, z - WALL / 2, length, WALL))
				2: out.append(Rect2(x - WALL / 2, z, WALL, length))
				3: out.append(Rect2(x - WALL / 2, z - length, WALL, length))


## 沿 cell 邊界的隔間牆。先以生成樹保留通路，其餘依 density 加牆。
static func _partitions(out: Array[Rect2], size: Vector2i, params: Dictionary, random: RandomNumberGenerator) -> void:
	var edges: Array = []
	for z: int in size.y:
		for x: int in size.x:
			if x + 1 < size.x:
				edges.append(Vector3i(x, z, 0))
			if z + 1 < size.y:
				edges.append(Vector3i(x, z, 1))
	var group: PackedInt32Array = PackedInt32Array(range(size.x * size.y))
	for edge: Vector3i in MapRandom.shuffled(edges, random):
		var a: int = group[edge.y * size.x + edge.x]
		var b: int = group[edge.y * size.x + edge.x + 1] if edge.z == 0 else group[(edge.y + 1) * size.x + edge.x]
		if a != b:
			for i: int in group.size():
				if group[i] == b:
					group[i] = a
		elif random.randf() < float(params.get("density", 0.6)):
			if edge.z == 0:
				out.append(Rect2(edge.x + 1 - WALL / 2, edge.y, WALL, 1))
			else:
				out.append(Rect2(edge.x, edge.y + 1 - WALL / 2, 1, WALL))


## 沿長邊的長條障礙物（管線、貨架），兩端留通道。
static func _aisles(out: Array[Rect2], size: Vector2i, params: Dictionary) -> void:
	var width: float = params.get("width", 0.3)
	var margin: float = 0.8
	if size.x >= size.y:
		for z: int in range(1, size.y):
			out.append(Rect2(margin, z - width / 2, size.x - margin * 2, width))
	else:
		for x: int in range(1, size.x):
			out.append(Rect2(x - width / 2, margin, width, size.y - margin * 2))


## 位於 cell 中央的家具（桌、床、椅），四周保留走道。width 上限 0.6。
static func _blocks(out: Array[Rect2], size: Vector2i, params: Dictionary, random: RandomNumberGenerator) -> void:
	var width: float = minf(params.get("width", 0.4), 0.6)
	var depth: float = width * 0.6
	for z: int in size.y:
		for x: int in size.x:
			if random.randf() < float(params.get("density", 0.6)):
				out.append(Rect2(x + 0.5 - width / 2, z + 0.5 - depth / 2, width, depth))
