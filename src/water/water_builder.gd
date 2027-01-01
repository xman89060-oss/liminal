class_name WaterBuilder
extends RefCounted
## 依房間模板的 water 深度（公尺）與高低差的 fill 產生水面、球池與水域。
## 整個 chunk 的水合併成一個 mesh，只佔一個 draw call。水面網格的 UV2.x 是該處實際水深。

const ReliefMesh: GDScript = preload("res://src/build3d/relief_mesh.gd")

## 與 docs/interfaces.md「共通」的開口尺寸一致
const OPEN_RATIO: float = 0.8
const DOOR_WIDTH: float = 1.2
const DOOR_MAX_RATIO: float = 0.6


static func build(plan: ChunkPlan, level: Dictionary, look: LevelLook) -> Node3D:
	var cell: float = level["cell_size"]
	var water: SurfaceTool = _tool()
	var balls: SurfaceTool = _tool()
	var has_water: bool = false
	var has_balls: bool = false
	var areas: Array[WaterArea] = []
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		var depth: float = depth_of(room)
		if depth > 0.0:
			has_water = true
			_add_surface(water, room.rect, cell, depth)
			_add_sides(water, plan, room, cell, depth)
			areas.append(_area(Rect2(Vector2(room.rect.position) * cell, Vector2(room.rect.size) * cell), 0.0, depth, "water"))
		for feature: Dictionary in room.template.get("relief", []):
			if not feature.has("fill"):
				continue
			var fill: String = feature["fill"]
			var liquid: float = RoomRelief.LIQUID_LEVEL[fill]
			var pieces: Array[Dictionary] = RoomRelief.feature_pieces(feature, room, cell)
			var bounds: Rect2 = pieces[0]["rect"]
			for piece: Dictionary in pieces:
				bounds = bounds.merge(piece["rect"])
				_add_filled(balls if fill == "balls" else water, piece, liquid)
			if fill == "balls":
				has_balls = true
			else:
				has_water = true
			areas.append(_area(bounds, -float(feature["depth"]), liquid, fill))
	if areas.is_empty():
		return null
	var root: Node3D = Node3D.new()
	root.name = "Water"
	for area: WaterArea in areas:
		root.add_child(area)
	if has_water:
		root.add_child(_instance("Surface", water, look.material("water")))
	if has_balls:
		# 先用一片平面代表球面，球在 M6-W9 加
		root.add_child(_instance("Balls", balls, look.material("prop")))
	return root


static func _tool() -> SurfaceTool:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func _instance(node_name: String, tool: SurfaceTool, material: Material) -> MeshInstance3D:
	var mesh: ArrayMesh = tool.commit()
	mesh.surface_set_material(0, material)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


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
	], [depth, depth, depth, depth])


## 高低差片段上、地面低於液面的部分。坡面露出液面的那一段不畫。
static func _add_filled(tool: SurfaceTool, piece: Dictionary, liquid: float) -> void:
	var low: float = piece["from"]
	var high: float = piece["to"]
	if low >= liquid:
		return
	var rect: Rect2 = piece["rect"]
	if high > liquid:
		rect = ReliefMesh.slice(piece, 0.0, (liquid - low) / (high - low))
	var corners: Array = []
	var depths: Array[float] = []
	for at: Vector2 in ReliefMesh.Ground.corners(rect):
		corners.append(Vector3(at.x, liquid, at.y))
		depths.append(maxf(liquid - RoomRelief.sample(piece, at), 0.0))
	_add_quad(tool, Vector3.UP, corners, depths)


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
				], [bottom, depth, depth, bottom])


## corners 由正面看為順時針；depths 寫進各角的 UV2.x。
static func _add_quad(tool: SurfaceTool, normal: Vector3, corners: Array, depths: Array) -> void:
	for index: int in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(normal)
		tool.set_uv2(Vector2(depths[index], 0.0))
		tool.add_vertex(corners[index])


## rect 是 chunk 本地公尺，水域從 bottom 到液面 top。
static func _area(rect: Rect2, bottom: float, top: float, wade: String) -> WaterArea:
	var area: WaterArea = WaterArea.new()
	area.depth = top - bottom
	area.wade_surface = wade
	area.follow_feet = true
	area.position = Vector3(rect.get_center().x, (bottom + top) / 2.0, rect.get_center().y)
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(rect.size.x, top - bottom, rect.size.y)
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = box
	area.add_child(shape)
	return area
