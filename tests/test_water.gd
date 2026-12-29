extends RefCounted

const CELL: float = 5.0


func _room(rect: Rect2i, water: float) -> ChunkPlan.PlacedRoom:
	var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	room.rect = rect
	room.template = {"water": water} if water > 0.0 else {}
	return room


## 整個 chunk 分成東西兩半，中間在 (7,0) 與 (8,0) 之間開一個口。
func _plan(west: float, east: float, opening: String) -> ChunkPlan:
	var plan: ChunkPlan = ChunkPlan.new()
	plan.rooms = [_room(Rect2i(0, 0, 8, 16), west), _room(Rect2i(8, 0, 8, 16), east)]
	plan.cells.resize(256)
	for i: int in 256:
		plan.cells[i] = 0 if i % 16 < 8 else 1
	if not opening.is_empty():
		plan.openings[Vector3i(7, 0, MapGenerator.E)] = opening
		plan.openings[Vector3i(8, 0, MapGenerator.W)] = opening
	return plan


func _build(plan: ChunkPlan) -> Node3D:
	var level: Dictionary = LevelData.level("L3")
	return WaterBuilder.build(plan, level, LevelLook.create(level))


func _vertices(root: Node3D) -> PackedVector3Array:
	var mesh: Mesh = (root.get_node("Surface") as MeshInstance3D).mesh
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func test_dry_chunk_builds_nothing() -> String:
	return "" if _build(_plan(0.0, 0.0, "wide")) == null else "沒有水時應回傳 null"


func test_surface_and_area_cover_the_room() -> String:
	var root: Node3D = _build(_plan(0.8, 0.0, ""))
	var vertices: PackedVector3Array = _vertices(root)
	var areas: Array[Node] = root.find_children("*", "Area3D", false, false)
	var result: String = ""
	if vertices.size() != 6 or areas.size() != 1:
		result = "應只有一片水面與一個水域"
	else:
		for vertex: Vector3 in vertices:
			if not is_equal_approx(vertex.y, 0.8) or vertex.x < 0.0 or vertex.x > 8 * CELL or vertex.z < 0.0 or vertex.z > 16 * CELL:
				result = "水面位置錯誤 %s" % vertex
		var area: WaterArea = areas[0]
		var box: BoxShape3D = (area.get_child(0) as CollisionShape3D).shape
		if area.collision_layer != 4 or area.collision_mask != 2:
			result = "水域碰撞層應為第 3 層、偵測第 2 層"
		if not box.size.is_equal_approx(Vector3(8 * CELL, 0.8, 16 * CELL)) or not area.position.is_equal_approx(Vector3(4 * CELL, 0.4, 8 * CELL)):
			result = "水域範圍錯誤 %s %s" % [area.position, box.size]
	root.free()
	return result


func test_opening_to_shallower_room_gets_a_side_face() -> String:
	for case: Array in [["wide", CELL], ["open", CELL * 0.8], ["door", 1.2]]:
		var root: Node3D = _build(_plan(0.8, 0.2, case[0]))
		var vertices: PackedVector3Array = _vertices(root)
		root.free()
		# 兩片水面加一片側面
		if vertices.size() != 18:
			return "%s 應多一片側面，頂點數 %d" % [case[0], vertices.size()]
		var side: PackedVector3Array = []
		for vertex: Vector3 in vertices:
			if is_equal_approx(vertex.x, 8 * CELL) and vertex.z > 0.0 and vertex.z < CELL or is_equal_approx(vertex.y, 0.2) and is_equal_approx(vertex.x, 8 * CELL) and (is_zero_approx(vertex.z) or is_equal_approx(vertex.z, CELL)):
				side.append(vertex)
		var width: float = 0.0
		for a: Vector3 in vertices.slice(6, 12):
			for b: Vector3 in vertices.slice(6, 12):
				width = maxf(width, absf(a.z - b.z))
		if not is_equal_approx(width, case[1]):
			return "%s 側面寬度 %f" % [case[0], width]
	return ""


func test_no_side_face_without_opening_or_between_equal_depths() -> String:
	for plan: ChunkPlan in [_plan(0.8, 0.0, ""), _plan(0.5, 0.5, "wide")]:
		var root: Node3D = _build(plan)
		var count: int = _vertices(root).size()
		var expected: int = 6 * root.find_children("*", "Area3D", false, false).size()
		root.free()
		if count != expected:
			return "不該有側面：%d" % count
	return ""


## Godot 以順時針為正面；水面朝上、側面朝向開口外側。
func test_faces_point_outward() -> String:
	for plan: ChunkPlan in [_plan(0.8, 0.0, "door"), _plan(0.0, 0.8, "door")]:
		var root: Node3D = _build(plan)
		var arrays: Array = (root.get_node("Surface") as MeshInstance3D).mesh.surface_get_arrays(0)
		root.free()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i: int in range(0, vertices.size(), 3):
			var front: Vector3 = (vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i]).normalized()
			# 法線存檔時有壓縮誤差，用內積比較
			if front.dot(normals[i]) < 0.99:
				return "三角形 %d 正面方向 %s 與法線 %s 不符" % [i / 3, front, normals[i]]
	return ""


func test_generated_pool_level_builds_one_mesh_with_water_material() -> String:
	var level: Dictionary = LevelData.level("L3")
	var look: LevelLook = LevelLook.create(level)
	var generator: MapGenerator = LevelData.generator(1, "L3")
	for x: int in 4:
		var plan: ChunkPlan = generator.generate(Vector2i(x, 0))
		var wet: int = 0
		for room: ChunkPlan.PlacedRoom in plan.rooms:
			if room.template.get("water", 0.0) > 0.0:
				wet += 1
		var root: Node3D = WaterBuilder.build(plan, level, look)
		if root == null:
			if wet > 0:
				return "有水的房間卻沒有產生內容"
			continue
		var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", false, false)
		var areas: int = root.find_children("*", "Area3D", false, false).size()
		var shared: bool = meshes.size() == 1 and (meshes[0] as MeshInstance3D).mesh.surface_get_material(0) == look.material("water")
		root.free()
		if not shared or areas != wet:
			return "chunk %d：應為一個共用材質的 mesh，水域 %d 個、有水房間 %d 間" % [x, areas, wet]
	return ""


## 進入新水域常常早於離開舊水域，深度不可因此歸零。
func test_player_depth_follows_overlapping_areas() -> String:
	var shallow: WaterArea = WaterArea.new()
	shallow.depth = 0.4
	var deep: WaterArea = WaterArea.new()
	deep.depth = 1.2
	var first: Player = Player.new()
	var second: Player = Player.new()
	second.peer_id = 2
	var other: Node3D = Node3D.new()
	var seen: Array[float] = []
	shallow.enter(first)
	seen.append(first.water_depth)
	deep.enter(first)
	seen.append(first.water_depth)
	shallow.exit(first)
	seen.append(first.water_depth)
	shallow.enter(second)
	deep.exit(first)
	seen.append(first.water_depth)
	seen.append(second.water_depth)
	shallow.enter(other)
	shallow.exit(other)
	for node: Node in [shallow, deep, first, second, other]:
		node.free()
	var expected: Array[float] = [0.4, 1.2, 1.2, 0.0, 0.4]
	return "" if seen == expected else "深度順序錯誤 %s" % [seen]
