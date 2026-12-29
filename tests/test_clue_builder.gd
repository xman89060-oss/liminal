extends RefCounted

const SEEDS: Array[int] = [1, 7, 12345]


func _chunks() -> Array[Vector2i]:
	return [Vector2i(0, 0), Vector2i(3, -5), Vector2i(-41, 37)]


func _solid(plan: ChunkPlan, face: Vector3i) -> bool:
	if plan.openings.has(face) or plan.room_at(face.x, face.y) == plan.passage_room:
		return false
	var next: Vector2i = Vector2i(face.x, face.y) + MapGenerator.STEP[face.z]
	if next.x < 0 or next.y < 0 or next.x >= MapGenerator.SIZE or next.y >= MapGenerator.SIZE:
		return true
	return plan.room_at(next.x, next.y) != plan.room_at(face.x, face.y)


func _vertices(node: Node3D) -> Array:
	var result: Array = []
	for child: Node in node.get_children():
		var mesh: Mesh = (child as MeshInstance3D).mesh
		for i: int in mesh.get_surface_count():
			result.append(mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX])
		result.append((child as MeshInstance3D).transform)
	return result


## 每個線索世界各取幾個有線索的 chunk。
func _clue_cases() -> Array:
	var result: Array = []
	for world_seed: int in SEEDS:
		var escape: EscapePlan = LevelData.escape_plan(world_seed)
		for id: String in escape.clue_by_level:
			var generator: MapGenerator = LevelData.generator(world_seed, id)
			for near: Vector2i in [Vector2i(9, 9), Vector2i(-20, 14)]:
				result.append({"seed": world_seed, "level": LevelData.level(id), "plan": generator.generate(generator.clue_chunk_for(near)), "escape": escape})
	return result


func test_every_chunk_shows_its_coordinate_on_solid_walls() -> String:
	ClueBuilder._escape = null
	for id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(id)
		var generator: MapGenerator = LevelData.generator(7, id)
		for coord: Vector2i in _chunks():
			var plan: ChunkPlan = generator.generate(coord)
			var node: Node3D = ClueBuilder.build(plan, level, null)
			if node == null or node.get_node_or_null("Plates") == null:
				return "%s %s 沒有門牌" % [id, coord]
			var plates: Node = node.get_node("Plates")
			var expected: Array = ["%+03d" % coord.x, "%+03d" % coord.y]
			var shown: Array = plates.get_meta("text")
			var faces: Array = plates.get_meta("faces")
			var clue: Node = node.get_node_or_null("Clue")
			node.free()
			if shown != expected:
				return "%s %s 門牌內容 %s" % [id, coord, shown]
			if clue != null:
				return "沒有 setup() 時不應產生線索"
			for face: Vector3i in faces:
				if not _solid(plan, face):
					return "%s %s 門牌貼在不是實牆的 %s" % [id, coord, face]
	return ""


func test_clue_content_matches_escape_plan() -> String:
	var seen: Dictionary = {}
	for case: Dictionary in _clue_cases():
		var plan: ChunkPlan = case["plan"]
		var escape: EscapePlan = case["escape"]
		ClueBuilder.setup(case["seed"])
		var node: Node3D = ClueBuilder.build(plan, case["level"], null)
		var clue: Node = node.get_node_or_null("Clue")
		if clue == null:
			node.free()
			return "%s %s 有線索卻沒有畫出來" % [case["level"]["id"], plan.coord]
		var expected: String = {
			"column": "%+03d|" % escape.chunk.x,
			"row": "|%+03d" % escape.chunk.y,
			"kind": escape.kind,
			"world": escape.level_id,
		}[plan.clue]
		var text: String = clue.get_meta("text")
		var clue_name: String = clue.get_meta("clue")
		var face: Vector3i = clue.get_meta("face", Vector3i(-1, -1, -1))
		var plate_faces: Array = node.get_node("Plates").get_meta("faces")
		node.free()
		seen[plan.clue] = true
		if clue_name != plan.clue or text != expected:
			return "線索 %s 內容 %s，應為 %s" % [plan.clue, text, expected]
		if plan.clue != "world":
			if not _solid(plan, face):
				return "線索貼在不是實牆的 %s" % face
			if face in plate_faces:
				return "線索與門牌疊在同一面牆"
	if seen.size() != EscapePlan.CLUES.size():
		return "沒有涵蓋四種線索：%s" % str(seen.keys())
	return ""


func test_same_chunk_builds_identically() -> String:
	for case: Dictionary in _clue_cases():
		ClueBuilder.setup(case["seed"])
		var first: Node3D = ClueBuilder.build(case["plan"], case["level"], null)
		# 中間插入別的 chunk，結果不可受造訪順序影響
		var generator: MapGenerator = LevelData.generator(case["seed"], case["level"]["id"])
		ClueBuilder.build(generator.generate(Vector2i(2, 2)), case["level"], null).free()
		var second: Node3D = ClueBuilder.build(generator.generate(case["plan"].coord), case["level"], null)
		var same: bool = _vertices(first) == _vertices(second)
		first.free()
		second.free()
		if not same:
			return "%s %s 兩次結果不同" % [case["level"]["id"], case["plan"].coord]
	return ""


func test_within_budget_and_facing_the_room() -> String:
	for case: Dictionary in _clue_cases():
		ClueBuilder.setup(case["seed"])
		var node: Node3D = ClueBuilder.build(case["plan"], case["level"], null)
		var surfaces: int = 0
		var triangles: int = 0
		var wrong: String = ""
		for child: Node in node.get_children():
			var mesh: ArrayMesh = (child as MeshInstance3D).mesh
			for i: int in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(i)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var index: Variant = arrays[Mesh.ARRAY_INDEX]
				var count: int = points.size() if index == null else index.size()
				surfaces += 1
				triangles += count / 3
				for t: int in range(0, count, 3):
					var a: int = t if index == null else index[t]
					var b: int = t + 1 if index == null else index[t + 1]
					var c: int = t + 2 if index == null else index[t + 2]
					# Godot 正面為順時針：外積與法線反向
					if (points[b] - points[a]).cross(points[c] - points[a]).dot(normals[a]) > 0.0:
						wrong = "%s 有背面朝外的三角形" % child.name
		node.free()
		if not wrong.is_empty():
			return wrong
		if surfaces > 4 or triangles > 2000:
			return "超出預算：draw call %d、三角形 %d" % [surfaces, triangles]
	return ""


func test_token_is_not_inside_obstacles() -> String:
	var checked: int = 0
	for world_seed: int in range(1, 13):
		var escape: EscapePlan = LevelData.escape_plan(world_seed)
		for id: String in escape.clue_by_level:
			if escape.clue_by_level[id] != "world":
				continue
			var level: Dictionary = LevelData.level(id)
			var generator: MapGenerator = LevelData.generator(world_seed, id)
			var plan: ChunkPlan = generator.generate(generator.clue_chunk_for(Vector2i(8, -8)))
			ClueBuilder.setup(world_seed)
			var node: Node3D = ClueBuilder.build(plan, level, null)
			var spot: Vector3 = (node.get_node("Clue") as Node3D).position
			node.free()
			var cell_size: float = level["cell_size"]
			var point: Vector2 = Vector2(spot.x, spot.z) / cell_size
			var room: ChunkPlan.PlacedRoom = plan.rooms[plan.clue_room]
			if not Rect2(room.rect).has_point(point):
				return "%s 物品不在線索房間內" % id
			for rect: Rect2 in RoomLayout.build(room):
				if rect.has_point(point):
					return "%s 物品卡在障礙物裡" % id
			checked += 1
	return "" if checked > 0 else "沒有測到任何物品"


## 建立出口世界的材質要數十毫秒，不能等到漫遊中第一次遇到世界線索才做。
func test_setup_prepares_exit_world_materials() -> String:
	ClueBuilder._looks.clear()
	ClueBuilder.setup(7)
	var exit_id: String = LevelData.escape_plan(7).level_id
	if not ClueBuilder._looks.has(exit_id):
		return "setup() 沒有先建立出口世界的外觀"
	var made: Dictionary = (ClueBuilder._looks[exit_id] as LevelLook)._materials
	if not made.has("floor") or not made.has("wall"):
		return "setup() 沒有先建立出口世界的材質"
	return ""


func test_every_glyph_and_passage_kind_has_strokes() -> String:
	for value: int in [-56, -9, 0, 3, 48, 107]:
		for letter: String in ClueBuilder.plate_text(value):
			if not ClueBuilder.Strokes.GLYPHS.has(letter):
				return "缺少字形 %s" % letter
	for kind: String in EscapePlan.KINDS:
		if ClueBuilder.Strokes.doodle_lines(kind, 1.0).is_empty():
			return "缺少塗鴉 %s" % kind
	return ""
