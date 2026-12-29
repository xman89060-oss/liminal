class_name WaterBuilder
extends RefCounted
## 依房間模板的 water 深度（公尺）產生水面與水域。整個 chunk 的水合併成一個 mesh，只佔一個 draw call。

## 與 docs/interfaces.md「共通」的開口尺寸一致
const OPEN_RATIO: float = 0.8
const DOOR_WIDTH: float = 1.2
const DOOR_MAX_RATIO: float = 0.6


static func build(plan: ChunkPlan, level: Dictionary, look: LevelLook) -> Node3D:
	var cell: float = level["cell_size"]
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root: Node3D = null
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		var depth: float = depth_of(room)
		if depth <= 0.0:
			continue
		if root == null:
			root = Node3D.new()
			root.name = "Water"
		_add_surface(tool, room.rect, cell, depth)
		_add_sides(tool, plan, room, cell, depth)
		root.add_child(_area(room.rect, cell, depth))
	if root == null:
		return null
	var mesh: ArrayMesh = tool.commit()
	mesh.surface_set_material(0, look.material("water"))
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "Surface"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	return root


static func depth_of(room: ChunkPlan.PlacedRoom) -> float:
	return maxf(float(room.template.get("water", 0.0)), 0.0)


static func opening_width(type: String, cell: float) -> float:
	match type:
		"wide":
			return cell
		"open":
			return cell * OPEN_RATIO
		_:
			return minf(DOOR_WIDTH, cell * DOOR_MAX_RATIO)


static func _add_surface(tool: SurfaceTool, rect: Rect2i, cell: float, depth: float) -> void:
	var start: Vector2 = Vector2(rect.position) * cell
	var end: Vector2 = Vector2(rect.end) * cell
	_add_quad(tool, Vector3.UP, [
		Vector3(start.x, depth, start.y), Vector3(end.x, depth, start.y),
		Vector3(end.x, depth, end.y), Vector3(start.x, depth, end.y),
	])


## 通往較淺房間的開口補上水的側面，否則水面看起來像懸空的玻璃板。
## chunk 邊界不補：看不到鄰居的水深，補錯會在兩片等深水面之間多出一道接縫。
static func _add_sides(tool: SurfaceTool, plan: ChunkPlan, room: ChunkPlan.PlacedRoom, cell: float, depth: float) -> void:
	var chunk: Rect2i = Rect2i(0, 0, MapGenerator.SIZE, MapGenerator.SIZE)
	for z: int in range(room.rect.position.y, room.rect.end.y):
		for x: int in range(room.rect.position.x, room.rect.end.x):
			for dir: int in 4:
				var step: Vector2i = MapGenerator.STEP[dir]
				var next: Vector2i = Vector2i(x, z) + step
				var key: Vector3i = Vector3i(x, z, dir)
				if room.rect.has_point(next) or not chunk.has_point(next) or not plan.openings.has(key):
					continue
				var bottom: float = depth_of(plan.rooms[plan.room_at(next.x, next.y)])
				if bottom >= depth:
					continue
				var center: Vector2 = (Vector2(x + 0.5, z + 0.5) + Vector2(step) * 0.5) * cell
				# 從開口外側看過來的右手方向
				var half: Vector2 = Vector2(step.y, -step.x) * opening_width(plan.openings[key], cell) * 0.5
				var left: Vector2 = center - half
				var right: Vector2 = center + half
				_add_quad(tool, Vector3(step.x, 0.0, step.y), [
					Vector3(left.x, bottom, left.y), Vector3(left.x, depth, left.y),
					Vector3(right.x, depth, right.y), Vector3(right.x, bottom, right.y),
				])


## corners 由正面看為順時針。
static func _add_quad(tool: SurfaceTool, normal: Vector3, corners: Array) -> void:
	for index: int in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(normal)
		tool.add_vertex(corners[index])


static func _area(rect: Rect2i, cell: float, depth: float) -> WaterArea:
	var area: WaterArea = WaterArea.new()
	area.depth = depth
	area.position = Vector3((rect.position.x + rect.size.x * 0.5) * cell, depth * 0.5, (rect.position.y + rect.size.y * 0.5) * cell)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(rect.size.x * cell, depth, rect.size.y * cell)
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = box
	area.add_child(shape)
	return area
