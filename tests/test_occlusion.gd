extends RefCounted

const OcclusionMap: GDScript = preload("res://src/build3d/occlusion_map.gd")


func _plan(id: String) -> ChunkPlan:
	return LevelData.generator(5, id).generate(Vector2i.ZERO)


## 牆只在自己覆蓋的像素上留下占比；門楣不算。
func test_map_marks_floor_standing_walls_only() -> String:
	var level: Dictionary = LevelData.level("L0")
	var plan: ChunkPlan = _plan("L0")
	var texel: float = MapGenerator.SIZE * float(level["cell_size"]) / OcclusionMap.SIZE
	var boxes: Array[WallBoxes.Box] = [
		WallBoxes.Box.new(AABB(Vector3(2 * texel, 0, 2 * texel), Vector3(texel, 2.8, texel * 0.5)), "wall"),
		WallBoxes.Box.new(AABB(Vector3(8 * texel, 2.1, 8 * texel), Vector3(texel, 0.7, texel)), "wall"),
	]
	var image: Image = OcclusionMap.paint(plan, level, boxes)
	if absf(image.get_pixel(2, 2).r - 0.5) > 0.01:
		return "半覆蓋的像素應約為 0.5，得到 %f" % image.get_pixel(2, 2).r
	if image.get_pixel(5, 5).r != 0.0 or image.get_pixel(8, 8).r != 0.0:
		return "空地或門楣下方不應有陰影"
	return ""


func test_map_stores_ceiling_height_per_room() -> String:
	var level: Dictionary = LevelData.level("L0")
	var plan: ChunkPlan = _plan("L0")
	var none: Array[WallBoxes.Box] = []
	var image: Image = OcclusionMap.paint(plan, level, none)
	var per_cell: int = OcclusionMap.SIZE / MapGenerator.SIZE
	for z: int in MapGenerator.SIZE:
		for x: int in MapGenerator.SIZE:
			var expected: float = WallBoxes.room_height(plan.rooms[plan.room_at(x, z)], level)
			var got: float = image.get_pixel(x * per_cell, z * per_cell).g * OcclusionMap.CEILING_RANGE
			if absf(got - expected) > 0.05:
				return "(%d,%d) 天花板高度 %f，應為 %f" % [x, z, got, expected]
	return ""


## chunk 的材質是複本，共用實例不可被改到。
func test_chunk_gets_its_own_materials() -> String:
	var level: Dictionary = LevelData.level("L0")
	var look: LevelLook = LevelLook.create(level)
	var chunk: Node3D = RoomBuilder.build(_plan("L0"), level, look)
	var mesh: ArrayMesh = (chunk.get_node("Mesh") as MeshInstance3D).mesh
	var error: String = ""
	for i: int in mesh.get_surface_count():
		var own: ShaderMaterial = mesh.surface_get_material(i)
		var shared: ShaderMaterial = look.material(mesh.surface_get_name(i))
		if own == shared or own.get_shader_parameter("occlusion_map") == null:
			error = "%s 沒有自己的接觸陰影圖" % mesh.surface_get_name(i)
		elif shared.get_shader_parameter("occlusion_map") != null:
			error = "%s 共用材質被改到" % mesh.surface_get_name(i)
	chunk.free()
	return error


## 踢腳板由 theme.baseboard 決定。
func test_baseboard_comes_from_theme() -> String:
	var level: Dictionary = LevelData.level("L0")
	var plain: Dictionary = level.duplicate(true)
	plain["theme"].erase("baseboard")
	# 下沉區與高台的收邊條也用 trim，這裡只看踢腳板
	var plan: ChunkPlan = _plan("L0")
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		room.template = room.template.duplicate()
		room.template.erase("relief")
	for case: Array in [[level, true], [plain, false]]:
		var chunk: Node3D = RoomBuilder.build(plan, case[0], LevelLook.create(case[0]))
		var has_trim: bool = (chunk.get_node("Mesh") as MeshInstance3D).mesh.surface_find_by_name("trim") >= 0
		chunk.free()
		if has_trim != case[1]:
			return "踢腳板有無不符 theme"
	return ""
