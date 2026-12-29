extends RefCounted

const RoomFixtures: GDScript = preload("res://src/build3d/room_fixtures.gd")
const Fixture: GDScript = preload("res://src/build3d/fixtures/fixture.gd")
const Slide: GDScript = preload("res://src/build3d/fixtures/slide.gd")
const Steps: GDScript = preload("res://src/build3d/fixtures/steps.gd")

## 固定物離房間邊界至少留這麼寬，開口與沿牆的路才不會被堵住
const WALKWAY: float = 1.5


func _templates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in LevelData.ids():
		for template: Dictionary in LevelData.rooms(id):
			if template.get("params", {}).has("fixture"):
				out.append(template)
	return out


func _room(template: Dictionary, turned: bool, seed_value: int) -> ChunkPlan.PlacedRoom:
	var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	room.template = template
	var size: Vector2i = Vector2i(int(template["footprint"][0]), int(template["footprint"][1]))
	room.rect = Rect2i(Vector2i(3, 2), Vector2i(size.y, size.x) if turned else size)
	room.seed = seed_value
	return room


func _plan(room: ChunkPlan.PlacedRoom) -> ChunkPlan:
	var plan: ChunkPlan = ChunkPlan.new()
	plan.rooms = [room]
	return plan


func _level(template: Dictionary) -> Dictionary:
	return LevelData.level(str(template["id"]).get_slice("_", 0))


func test_l3_has_the_three_fixtures() -> String:
	var kinds: Array[String] = []
	for template: Dictionary in _templates():
		kinds.append(template["params"]["fixture"])
	for kind: String in ["steps", "slide", "light_shaft"]:
		if not kind in kinds:
			return "沒有任何房間使用 %s" % kind
	return ""


func test_fixtures_leave_a_walkway_along_the_walls() -> String:
	for template: Dictionary in _templates():
		var level: Dictionary = _level(template)
		var cell: float = level["cell_size"]
		for turned: bool in [false, true]:
			for seed_value: int in 8:
				var room: ChunkPlan.PlacedRoom = _room(template, turned, seed_value)
				var inside: Rect2 = Rect2(Vector2(room.rect.position) * cell, Vector2(room.rect.size) * cell).grow(-WALKWAY)
				var shape: Fixture = RoomFixtures.shape(_plan(room), level)
				var points: PackedVector3Array = PackedVector3Array()
				for bounds: AABB in shape.boxes + shape.footprints:
					points.append_array([bounds.position, bounds.end])
				for hull: PackedVector3Array in shape.hulls:
					points.append_array(hull)
				for point: Vector3 in points:
					var flat: Vector2 = Vector2(point.x, point.z)
					if not inside.grow(0.001).has_point(flat):
						return "%s 轉 %s 種子 %d 太靠牆 %s" % [template["id"], turned, seed_value, point]
	return ""


## 玩家要走得上平台：斜坡頂要接上平台、坡度小於可行走角度，平台碰撞不可凸出斜坡。
func test_stairs_are_walkable() -> String:
	for template: Dictionary in _templates():
		if template["params"]["fixture"] != "steps":
			continue
		var shape: Fixture = RoomFixtures.shape(_plan(_room(template, false, 1)), _level(template))
		var deck: AABB = shape.boxes[0]
		var ramps: int = 0
		for hull: PackedVector3Array in shape.hulls:
			if hull.size() != 6:
				continue
			ramps += 1
			var foot: Vector3 = hull[0]
			var top: Vector3 = hull[1]
			var slope: float = atan2(top.y - foot.y, Vector2(top.x - foot.x, top.z - foot.z).length())
			if slope > deg_to_rad(35.0):
				return "%s 坡太陡" % template["id"]
			if not is_equal_approx(top.y, deck.end.y) or minf(absf(top.x - deck.position.x), absf(top.x - deck.end.x)) > 0.001:
				return "%s 斜坡沒有接上平台" % template["id"]
		if ramps != 2:
			return "%s 應該有兩道斜坡" % template["id"]
	return ""


func test_slide_leaves_the_ceiling_between_lamps() -> String:
	for template: Dictionary in _templates():
		if template["params"]["fixture"] != "slide":
			continue
		var level: Dictionary = _level(template)
		var cell: float = level["cell_size"]
		var ceiling: float = float(level["height"]) * float(template.get("height_scale", 1.0))
		for seed_value: int in 12:
			var line: Slide.Path = Slide.path(_room(template, false, seed_value), level)
			if line.points[0].y <= ceiling:
				return "滑梯沒有伸進天花板"
			var at: Vector2 = Vector2(line.points[0].x, line.points[0].z)
			var lamp: Vector2 = ((at / cell).floor() + Vector2(0.5, 0.5)) * cell
			var gap: Vector2 = (at - lamp).abs()
			if maxf(gap.x, gap.y) < LevelLook.create(level).lamp_mesh().get_aabb().size.x / 2.0 + Slide.OUTER:
				return "種子 %d 穿過燈具" % seed_value
	return ""


func test_chunk_with_fixtures_is_deterministic_and_within_budget() -> String:
	var level: Dictionary = LevelData.level("L3")
	var look: LevelLook = LevelLook.create(level)
	var seen: Dictionary = {}
	var generator: MapGenerator = LevelData.generator(5, "L3")
	for i: int in 169:
		if seen.size() == 3:
			break
		var plan: ChunkPlan = generator.generate(Vector2i(i % 13 - 6, i / 13 - 6))
		var kinds: Array = plan.rooms.map(RoomFixtures.kind).filter(func(k: String) -> bool: return not k.is_empty() and not seen.has(k))
		if kinds.is_empty():
			continue
		for kind: String in kinds:
			seen[kind] = true
		var texts: Array[String] = []
		for attempt: int in 2:
			var chunk: Node3D = RoomBuilder.build(plan, level, look)
			var error: String = _check(chunk)
			var mesh: ArrayMesh = (chunk.get_node("Fixtures") as MeshInstance3D).mesh
			var parts: Array = []
			for surface: int in mesh.get_surface_count():
				parts.append(mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
			texts.append(str(parts))
			chunk.free()
			if not error.is_empty():
				return "%s %s" % [plan.coord, error]
		if texts[0] != texts[1]:
			return "%s 兩次結果不同" % plan.coord
	return "" if seen.size() == 3 else "找不到三種固定物的 chunk：%s" % [seen.keys()]


func _check(chunk: Node3D) -> String:
	var lamps: MultiMesh = (chunk.get_node("Lamps") as MultiMeshInstance3D).multimesh
	var triangles: int = lamps.instance_count * lamps.mesh.get_faces().size() / 3
	var draws: int = 1
	for child: String in ["Mesh", "Fixtures"]:
		var mesh: ArrayMesh = (chunk.get_node(child) as MeshInstance3D).mesh
		draws += mesh.get_surface_count()
		for i: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(i)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			triangles += indices.size() / 3
			for t: int in range(0, indices.size(), 3):
				var a: Vector3 = vertices[indices[t]]
				var facing: Vector3 = (vertices[indices[t + 1]] - a).cross(vertices[indices[t + 2]] - a)
				if facing.dot(normals[indices[t]] + normals[indices[t + 1]] + normals[indices[t + 2]]) >= 0.0:
					return "%s 有面朝反了" % mesh.surface_get_name(i)
	if triangles > 30000:
		return "三角形 %d 超過 3 萬" % triangles
	if draws > 40:
		return "draw call %d 超過 40" % draws
	return ""
