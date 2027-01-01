class_name WallBoxes
extends RefCounted
## 把 ChunkPlan 轉成牆體的軸向方塊（chunk 本地座標，單位公尺）。純資料，不含節點。

const RoomFixtures: GDScript = preload("res://src/build3d/room_fixtures.gd")

class Box:
	extends RefCounted
	var aabb: AABB
	var surface: String

	func _init(bounds: AABB, surface_name: String) -> void:
		aabb = bounds
		surface = surface_name


## 一條 cell 邊界。height 為 0 代表沒有牆；gap_top 為 0 代表沒有開口。
class Edge:
	extends RefCounted
	var height: float = 0.0
	## 開口兩側牆垛的長度
	var side: float = 0.0
	var gap_top: float = 0.0


const OPEN_RATIO: float = 0.8
const DOOR_WIDTH: float = 1.2
const DOOR_MAX_RATIO: float = 0.6
const DOOR_HEIGHT: float = 2.1
## 其他 layout（blocks、aisles）是家具，由 PropBuilder 建立。
const WALL_LAYOUTS: Array[String] = ["pillars", "stubs", "partitions"]
const SNAP: float = 0.001


static func room_height(room: ChunkPlan.PlacedRoom, level: Dictionary) -> float:
	return float(level["height"]) * float(room.template.get("height_scale", 1.0))


## 跨 chunk 的開口高度。看不到鄰居的房間，所以取該世界最矮的天花板，兩側才不會露出破洞。
static func border_top(level: Dictionary) -> float:
	var scale: float = 1.0
	for template: Dictionary in LevelData.rooms(level["id"]):
		scale = minf(scale, float(template.get("height_scale", 1.0)))
	return float(level["height"]) * scale


## cell 邊界上的牆與開口。牆厚一半在邊界兩側；chunk 邊緣只建自己這一半。
static func walls(plan: ChunkPlan, level: Dictionary) -> Array[Box]:
	var size: int = MapGenerator.SIZE
	var cell: float = level["cell_size"]
	var half: float = RoomLayout.WALL * cell / 2
	var limit: float = size * cell
	var top: float = border_top(level)
	# across：沿 X 軸、位於 z = k 的邊；down：沿 Z 軸、位於 x = k 的邊
	var across: Dictionary = {}
	var down: Dictionary = {}
	for k: int in size + 1:
		for i: int in size:
			across[Vector2i(i, k)] = _edge(plan, level, Vector2i(i, k - 1), Vector2i(i, k), MapGenerator.S, top)
			down[Vector2i(k, i)] = _edge(plan, level, Vector2i(k - 1, i), Vector2i(k, i), MapGenerator.E, top)
	var out: Array[Box] = []
	for k: int in size + 1:
		for i: int in size + 1:
			_post(out, [across.get(Vector2i(i - 1, k)), across.get(Vector2i(i, k)), down.get(Vector2i(i, k - 1)), down.get(Vector2i(i, k))], Vector2(i * cell, k * cell), half, limit)
	for k: int in size + 1:
		for i: int in size:
			for span: Vector4 in _spans(across[Vector2i(i, k)], cell, half):
				_add(out, Vector2(i * cell + span.x, k * cell - half), Vector2(i * cell + span.y, k * cell + half), span.z, span.w, limit)
			for span: Vector4 in _spans(down[Vector2i(k, i)], cell, half):
				_add(out, Vector2(k * cell - half, i * cell + span.x), Vector2(k * cell + half, i * cell + span.y), span.z, span.w, limit)
	return out


## 房間內部的半截牆、隔間與柱子（一律頂到天花板），以及固定物的佔地。
static func obstacles(plan: ChunkPlan, level: Dictionary) -> Array[Box]:
	var cell: float = level["cell_size"]
	var out: Array[Box] = []
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		var layout: String = room.template.get("layout", "empty")
		if not layout in WALL_LAYOUTS:
			continue
		var height: float = room_height(room, level)
		var relief: Array[Dictionary] = RoomRelief.pieces(room, level)
		for rect: Rect2 in RoomLayout.build(room):
			var area: Rect2 = Rect2(rect.position * cell, rect.size * cell)
			# 站在下沉區裡的柱子往下延伸到坑底
			var bottom: float = 0.0
			for piece: Dictionary in relief:
				if area.intersects(piece["rect"]):
					bottom = minf(bottom, minf(piece["from"], piece["to"]))
			var bounds: AABB = AABB(Vector3(area.position.x, bottom, area.position.y), Vector3(area.size.x, height - bottom, area.size.y))
			out.append(Box.new(bounds, "pillar" if layout == "pillars" else "wall"))
	for bounds: AABB in RoomFixtures.shape(plan, level).footprints:
		out.append(Box.new(bounds, RoomFixtures.FOOTPRINT))
	return out


## 把相接且截面相同的方塊併成長條，減少三角形與碰撞形狀。
static func merged(boxes: Array[Box]) -> Array[Box]:
	return _merge_axis(_merge_axis(boxes, Vector3.AXIS_X), Vector3.AXIS_Z)


static func _merge_axis(boxes: Array[Box], axis: int) -> Array[Box]:
	var other: int = Vector3.AXIS_Z if axis == Vector3.AXIS_X else Vector3.AXIS_X
	var groups: Dictionary = {}
	for box: Box in boxes:
		var key: Array = [box.surface, snappedf(box.aabb.position.y, SNAP), snappedf(box.aabb.size.y, SNAP), snappedf(box.aabb.position[other], SNAP), snappedf(box.aabb.size[other], SNAP)]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(box)
	var out: Array[Box] = []
	for group: Array in groups.values():
		group.sort_custom(func(a: Box, b: Box) -> bool: return a.aabb.position[axis] < b.aabb.position[axis])
		var current: Box = group[0]
		for i: int in range(1, group.size()):
			var next: Box = group[i]
			if next.aabb.position[axis] <= current.aabb.end[axis] + SNAP:
				current = Box.new(current.aabb.merge(next.aabb), current.surface)
			else:
				out.append(current)
				current = next
		out.append(current)
	return out


## a 是北側或西側的 cell，b 是另一側；dir 是從 a 看向 b 的方向。
static func _edge(plan: ChunkPlan, level: Dictionary, a: Vector2i, b: Vector2i, dir: int, top: float) -> Edge:
	var edge: Edge = Edge.new()
	var has_a: bool = a.x >= 0 and a.y >= 0
	var has_b: bool = b.x < MapGenerator.SIZE and b.y < MapGenerator.SIZE
	if has_a and has_b and plan.room_at(a.x, a.y) == plan.room_at(b.x, b.y):
		return edge
	var lowest: float = INF
	for cell: Vector2i in [a, b]:
		if (cell == a and has_a) or (cell == b and has_b):
			var height: float = room_height(plan.rooms[plan.room_at(cell.x, cell.y)], level)
			edge.height = maxf(edge.height, height)
			lowest = minf(lowest, height)
	var key: Vector3i = Vector3i(a.x, a.y, dir) if has_a else Vector3i(b.x, b.y, (dir + 2) % 4)
	var type: String = plan.openings.get(key, "")
	if type.is_empty():
		return edge
	var length: float = level["cell_size"]
	var width: float = length
	if type == "open":
		width = length * OPEN_RATIO
	elif type == "door":
		width = minf(DOOR_WIDTH, length * DOOR_MAX_RATIO)
	edge.side = (length - width) / 2
	if not (has_a and has_b):
		lowest = minf(lowest, top)
	edge.gap_top = minf(lowest, DOOR_HEIGHT) if type == "door" else lowest
	return edge


## 邊上要建的區段，扣掉兩端轉角柱：x = 起點、y = 終點、z = 底、w = 頂。
static func _spans(edge: Edge, length: float, half: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	if edge.height <= 0.0:
		return out
	if edge.gap_top <= 0.0:
		out.append(Vector4(half, length - half, 0, edge.height))
		return out
	if edge.side > 0.0:
		out.append(Vector4(half, edge.side, 0, edge.height))
		out.append(Vector4(length - edge.side, length - half, 0, edge.height))
	if edge.height > edge.gap_top + SNAP:
		var from: float = edge.side if edge.side > 0.0 else half
		out.append(Vector4(from, length - from, edge.gap_top, edge.height))
	return out


## 格點上的轉角柱。四周只有門楣時柱子懸空，不可擋住無牆的開口。
static func _post(out: Array[Box], edges: Array, at: Vector2, half: float, limit: float) -> void:
	var bottom: float = INF
	var top: float = 0.0
	for edge: Edge in edges:
		if edge == null or edge.height <= 0.0:
			continue
		var from: float = edge.gap_top if edge.side <= 0.0 else 0.0
		if edge.height > from + SNAP:
			bottom = minf(bottom, from)
			top = maxf(top, edge.height)
	if top > 0.0:
		_add(out, at - Vector2(half, half), at + Vector2(half, half), bottom, top, limit)


static func _add(out: Array[Box], from: Vector2, to: Vector2, bottom: float, top: float, limit: float) -> void:
	var low: Vector2 = from.max(Vector2.ZERO)
	var high: Vector2 = to.min(Vector2(limit, limit))
	out.append(Box.new(AABB(Vector3(low.x, bottom, low.y), Vector3(high.x - low.x, top - bottom, high.y - low.y)), "wall"))
