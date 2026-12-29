extends RefCounted

const SIZE: int = MapGenerator.SIZE
## 取樣用的微小偏移，遠小於任何牆厚
const E: float = 0.01


func _plans(id: String, count: int) -> Array[ChunkPlan]:
	var generator: MapGenerator = LevelData.generator(5, id)
	var out: Array[ChunkPlan] = []
	for i: int in count:
		out.append(generator.generate(Vector2i(i % 3 - 1, i / 3 - 1)))
	return out


func _inside(boxes: Array[WallBoxes.Box], point: Vector3) -> bool:
	for box: WallBoxes.Box in boxes:
		if box.aabb.has_point(point):
			return true
	return false


## 邊界上 along 公尺處的世界座標；chunk 邊緣的牆只有內側一半，因此往內偏移。
func _on_edge(cell: float, x: int, z: int, dir: int, along: float, y: float) -> Vector3:
	var line: float
	match dir:
		MapGenerator.N, MapGenerator.S:
			line = (z + int(dir == MapGenerator.S)) * cell
			line = clampf(line, E, SIZE * cell - E)
			return Vector3(x * cell + along, y, line)
	line = (x + int(dir == MapGenerator.E)) * cell
	line = clampf(line, E, SIZE * cell - E)
	return Vector3(line, y, z * cell + along)


## 逐一檢查每個房間邊界：實牆不可有洞，開口寬高符合介面，開口上方要封住。
func test_walls_and_openings_match_the_plan() -> String:
	for id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(id)
		var cell: float = level["cell_size"]
		for plan: ChunkPlan in _plans(id, 4):
			var walls: Array[WallBoxes.Box] = WallBoxes.merged(WallBoxes.walls(plan, level))
			for z: int in SIZE:
				for x: int in SIZE:
					for dir: int in 4:
						var error: String = _check_edge(plan, level, walls, x, z, dir)
						if not error.is_empty():
							return "%s %s (%d,%d,%d) %s" % [id, plan.coord, x, z, dir, error]
			if walls.any(func(b: WallBoxes.Box) -> bool: return b.aabb.position.x < -E or b.aabb.end.x > SIZE * cell + E or b.aabb.position.z < -E or b.aabb.end.z > SIZE * cell + E):
				return "%s %s 牆超出 chunk" % [id, plan.coord]
	return ""


func _check_edge(plan: ChunkPlan, level: Dictionary, walls: Array[WallBoxes.Box], x: int, z: int, dir: int) -> String:
	var cell: float = level["cell_size"]
	var next: Vector2i = Vector2i(x, z) + MapGenerator.STEP[dir]
	var inside: bool = next.x >= 0 and next.y >= 0 and next.x < SIZE and next.y < SIZE
	var height: float = WallBoxes.room_height(plan.rooms[plan.room_at(x, z)], level)
	var high: float = height
	var low: float = height
	if inside:
		if plan.room_at(next.x, next.y) == plan.room_at(x, z):
			if _inside(walls, _on_edge(cell, x, z, dir, cell / 2, 1.0)):
				return "同房間之間有牆"
			return ""
		var other: float = WallBoxes.room_height(plan.rooms[plan.room_at(next.x, next.y)], level)
		high = maxf(height, other)
		low = minf(height, other)
	else:
		low = minf(height, WallBoxes.border_top(level))
	var type: String = plan.openings.get(Vector3i(x, z, dir), "")
	if type.is_empty():
		for i: int in 21:
			var along: float = lerpf(E, cell - E, i / 20.0)
			if not _inside(walls, _on_edge(cell, x, z, dir, along, 0.1)) or not _inside(walls, _on_edge(cell, x, z, dir, along, high - E)):
				return "實牆有洞"
		return ""
	var width: float = cell
	var top: float = low
	if type == "open":
		width = cell * 0.8
	elif type == "door":
		width = minf(1.2, cell * 0.6)
		top = minf(2.1, low)
	# 無牆開口兩端可能有別的牆的轉角柱
	var slack: float = RoomLayout.WALL * cell / 2 if type == "wide" else 0.0
	for along: float in [(cell - width) / 2 + slack + E, cell / 2, (cell + width) / 2 - slack - E]:
		for y: float in [0.1, top - E]:
			if _inside(walls, _on_edge(cell, x, z, dir, along, y)):
				return "%s 開口被擋住" % type
		if high > top + E and not _inside(walls, _on_edge(cell, x, z, dir, along, top + E)):
			return "%s 開口上方沒封住" % type
	if type != "wide":
		for along: float in [(cell - width) / 2 - E, (cell + width) / 2 + E]:
			if not _inside(walls, _on_edge(cell, x, z, dir, along, 1.0)):
				return "%s 開口太寬" % type
	return ""


## 目前資料沒有矮房間與高差組合的全部情況，用手動配置涵蓋門楣與懸空轉角柱。
func test_height_differences_leave_no_holes() -> String:
	var level: Dictionary = LevelData.level("L1")
	var plan: ChunkPlan = _plans("L1", 1)[0]
	var tall: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	tall.template = {"height_scale": 2.0}
	tall.rect = Rect2i(1, 1, 1, 1)
	var low: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	low.template = {}
	low.rect = Rect2i(0, 0, SIZE, SIZE)
	plan.rooms = [low, tall]
	plan.cells.fill(0)
	plan.cells[SIZE + 1] = 1
	plan.openings.clear()
	# 與生成器一致：開口兩側都登記
	for dir: int in 4:
		var next: Vector2i = Vector2i(1, 1) + MapGenerator.STEP[dir]
		plan.openings[Vector3i(1, 1, dir)] = "wide"
		plan.openings[Vector3i(next.x, next.y, (dir + 2) % 4)] = "wide"
	var cell: float = level["cell_size"]
	var walls: Array[WallBoxes.Box] = WallBoxes.merged(WallBoxes.walls(plan, level))
	for corner: Vector2 in [Vector2(1, 1), Vector2(2, 1), Vector2(1, 2), Vector2(2, 2)]:
		if _inside(walls, Vector3(corner.x * cell, 1.0, corner.y * cell)):
			return "無牆開口的轉角出現落地柱"
		if not _inside(walls, Vector3(corner.x * cell, level["height"] + 1.0, corner.y * cell)):
			return "高低差的轉角沒封住"
	return ""


func test_same_input_same_geometry() -> String:
	for id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(id)
		var texts: Array[String] = []
		for attempt: int in 2:
			var plan: ChunkPlan = LevelData.generator(9, id).generate(Vector2i(2, -3))
			var boxes: Array[WallBoxes.Box] = WallBoxes.walls(plan, level)
			boxes.append_array(WallBoxes.obstacles(plan, level))
			var parts: Array = [RoomBuilder.lamps(plan, level)]
			for box: WallBoxes.Box in WallBoxes.merged(boxes):
				parts.append([box.surface, box.aabb])
			texts.append(str(parts))
		if texts[0] != texts[1]:
			return "%s 兩次結果不同" % id
	return ""


func test_built_chunk_is_within_budget_and_solid() -> String:
	for id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(id)
		var look: LevelLook = LevelLook.create(level)
		for plan: ChunkPlan in _plans(id, 9):
			var chunk: Node3D = RoomBuilder.build(plan, level, look)
			var error: String = _check_chunk(chunk, plan, level)
			chunk.free()
			if not error.is_empty():
				return "%s %s %s" % [id, plan.coord, error]
	return ""


func _check_chunk(chunk: Node3D, plan: ChunkPlan, level: Dictionary) -> String:
	var mesh: ArrayMesh = (chunk.get_node("Mesh") as MeshInstance3D).mesh
	var lamps: MultiMesh = (chunk.get_node("Lamps") as MultiMeshInstance3D).multimesh
	if lamps.instance_count != RoomBuilder.lamps(plan, level).size() or lamps.instance_count == 0:
		return "燈具數量不符"
	if mesh.get_surface_count() + 1 > 40:
		return "draw call 超過 40"
	var triangles: int = lamps.instance_count * lamps.mesh.get_faces().size() / 3
	for i: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		triangles += indices.size() / 3
		for t: int in range(0, indices.size(), 3):
			var a: Vector3 = vertices[indices[t]]
			var facing: Vector3 = (vertices[indices[t + 1]] - a).cross(vertices[indices[t + 2]] - a)
			if facing.dot(normals[indices[t]]) >= 0.0:
				return "%s 有面朝反了" % mesh.surface_get_name(i)
	if triangles > 30000:
		return "三角形 %d 超過 3 萬" % triangles
	var body: StaticBody3D = chunk.get_node("Body")
	if body.collision_layer != 1 or body.get_shape_owners().size() < 2:
		return "碰撞體設定錯誤"
	return ""


func test_lamps_attach_to_the_ceiling_clear_of_walls() -> String:
	for id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(id)
		var cell: float = level["cell_size"]
		for plan: ChunkPlan in _plans(id, 4):
			var boxes: Array[WallBoxes.Box] = WallBoxes.obstacles(plan, level)
			for lamp: Vector3 in RoomBuilder.lamps(plan, level):
				var room: ChunkPlan.PlacedRoom = plan.rooms[plan.room_at(int(lamp.x / cell), int(lamp.z / cell))]
				if not is_equal_approx(lamp.y, WallBoxes.room_height(room, level)):
					return "%s 燈具高度錯誤 %s" % [id, lamp]
				if _inside(boxes, lamp):
					return "%s 燈具卡在牆裡 %s" % [id, lamp]
	return ""
