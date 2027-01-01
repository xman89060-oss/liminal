class_name RoomBuilder
extends RefCounted
## 整個 chunk 的牆、地板、天花板、開口、燈具外觀與碰撞。
## 回傳節點以 chunk 西北角地面為原點，由呼叫端依 plan.coord 擺放。
## 子節點：Mesh、Body、Lamps，有階梯、滑梯等固定物時另有 Fixtures；呼叫端不必再擺燈具模型。
## 房間有 relief（下沉、高台、坡道）時，地板的網格與碰撞跟著起伏。

const RoomFixtures: GDScript = preload("res://src/build3d/room_fixtures.gd")
const Fixture: GDScript = preload("res://src/build3d/fixtures/fixture.gd")
const OcclusionMap: GDScript = preload("res://src/build3d/occlusion_map.gd")
const ReliefMesh: GDScript = preload("res://src/build3d/relief_mesh.gd")

const WORLD_LAYER: int = 1
## 踢腳板凸出牆面的距離
const BASEBOARD_OUT: float = 0.012
const FLOOR_THICKNESS: float = 1.0
## 下沉區底下至少還要有這麼厚的碰撞
const PIT_BASE: float = 0.2
## cell 小於這個邊長時燈具隔格放置，避免過密
const SPARSE_CELL: float = 3.0


static func build(plan: ChunkPlan, level: Dictionary, look: LevelLook) -> Node3D:
	var boxes: Array[WallBoxes.Box] = WallBoxes.walls(plan, level)
	boxes.append_array(WallBoxes.obstacles(plan, level))
	boxes = WallBoxes.merged(boxes)
	var cell: float = level["cell_size"]
	var side: float = MapGenerator.SIZE * cell

	var mesher: ChunkMesher = ChunkMesher.new()
	for box: WallBoxes.Box in boxes:
		if box.surface != RoomFixtures.FOOTPRINT:
			mesher.box(box.surface, box.aabb)
	var ground: ReliefMesh.Ground = ReliefMesh.collect(plan, level)
	var floors: Array[Rect2] = ground.floor_rects(side)
	for rect: Rect2 in floors:
		mesher.quad("floor", Vector3(rect.position.x, 0, rect.position.y), Vector3(rect.size.x, 0, 0), Vector3(0, 0, rect.size.y), Vector3.UP)
	ReliefMesh.draw(mesher, ground)
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		if RoomFixtures.replaces_ceiling(room):
			continue
		var rect: Rect2 = Rect2(Vector2(room.rect.position) * cell, Vector2(room.rect.size) * cell)
		var height: float = WallBoxes.room_height(room, level)
		mesher.quad("ceiling", Vector3(rect.position.x, height, rect.end.y), Vector3(rect.size.x, 0, 0), Vector3(0, 0, -rect.size.y), Vector3.DOWN)

	_baseboards(mesher, boxes, float(level.get("theme", {}).get("baseboard", 0.0)))

	var root: Node3D = Node3D.new()
	root.name = "Chunk_%d_%d" % [plan.coord.x, plan.coord.y]
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.name = "Mesh"
	visual.mesh = mesher.mesh(look)
	var occlusion: ImageTexture = OcclusionMap.bake(plan, level, boxes)
	_add_occlusion(visual.mesh, occlusion, side)
	root.add_child(visual)
	var fixtures: MeshInstance3D = RoomFixtures.build(plan, level, look, occlusion)
	if fixtures != null:
		root.add_child(fixtures)
	var solid: Array[WallBoxes.Box] = boxes.filter(func(box: WallBoxes.Box) -> bool: return box.surface != RoomFixtures.FOOTPRINT)
	# 地板碰撞的側面同時是下沉區的坑壁
	var thickness: float = maxf(FLOOR_THICKNESS, ground.deepest + PIT_BASE)
	for rect: Rect2 in floors:
		solid.append(WallBoxes.Box.new(AABB(Vector3(rect.position.x, -thickness, rect.position.y), Vector3(rect.size.x, thickness, rect.size.y)), "floor"))
	for bounds: AABB in ground.boxes(thickness):
		solid.append(WallBoxes.Box.new(bounds, "floor"))
	var shape: Fixture = RoomFixtures.shape(plan, level)
	for bounds: AABB in shape.boxes:
		solid.append(WallBoxes.Box.new(bounds, RoomFixtures.FOOTPRINT))
	var hulls: Array[PackedVector3Array] = ground.hulls(thickness)
	hulls.append_array(shape.hulls)
	root.add_child(_body(solid, hulls))
	root.add_child(_lamp_instances(lamps(plan, level), look.lamp_mesh()))
	return root


## theme.baseboard 是踢腳板高度（公尺），0 代表沒有。只是外觀，不加碰撞。
static func _baseboards(mesher: ChunkMesher, boxes: Array[WallBoxes.Box], height: float) -> void:
	if height <= 0.0:
		return
	var out: Vector3 = Vector3(BASEBOARD_OUT, 0, BASEBOARD_OUT)
	for box: WallBoxes.Box in boxes:
		if box.aabb.position.y <= 0.0:
			var size: Vector3 = Vector3(box.aabb.size.x, height, box.aabb.size.z)
			mesher.box("trim", AABB(box.aabb.position - out, size + out * 2.0))


## 接觸陰影圖每個 chunk 不同，所以複製一份材質；look 的共用實例不變。
static func _add_occlusion(mesh: ArrayMesh, map: ImageTexture, side: float) -> void:
	for i: int in mesh.get_surface_count():
		var shared: ShaderMaterial = mesh.surface_get_material(i) as ShaderMaterial
		if shared == null:
			continue
		var own: ShaderMaterial = shared.duplicate()
		own.set_shader_parameter("occlusion_map", map)
		own.set_shader_parameter("occlusion_size", side)
		mesh.surface_set_material(i, own)


## 燈具的天花板貼附點（chunk 本地座標），順序固定為先 z 後 x。
static func lamps(plan: ChunkPlan, level: Dictionary) -> PackedVector3Array:
	var cell: float = level["cell_size"]
	var sparse: bool = cell < SPARSE_CELL
	var result: PackedVector3Array = PackedVector3Array()
	for z: int in MapGenerator.SIZE:
		for x: int in MapGenerator.SIZE:
			if sparse and (x + z) % 2 == 1:
				continue
			var height: float = WallBoxes.room_height(plan.rooms[plan.room_at(x, z)], level)
			result.append(Vector3((x + 0.5) * cell, height, (z + 0.5) * cell))
	return result


## 用 shape owner 而不是 CollisionShape3D 節點，一個 chunk 可省下數百個節點。
static func _body(boxes: Array[WallBoxes.Box], hulls: Array[PackedVector3Array]) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var shapes: Dictionary = {}
	for box: WallBoxes.Box in boxes:
		var size: Vector3 = box.aabb.size
		if not shapes.has(size):
			var shape: BoxShape3D = BoxShape3D.new()
			shape.size = size
			shapes[size] = shape
		var id: int = body.create_shape_owner(body)
		body.shape_owner_set_transform(id, Transform3D(Basis.IDENTITY, box.aabb.get_center()))
		body.shape_owner_add_shape(id, shapes[size])
	for points: PackedVector3Array in hulls:
		var hull: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
		hull.points = points
		body.shape_owner_add_shape(body.create_shape_owner(body), hull)
	return body


static func _lamp_instances(positions: PackedVector3Array, mesh: Mesh) -> MultiMeshInstance3D:
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = positions.size()
	for i: int in positions.size():
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.name = "Lamps"
	instance.multimesh = multi
	return instance
