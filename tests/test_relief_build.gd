extends RefCounted
## 高低差的建構（M6-B）：碰撞與網格，用手工擺的房間驗證。

const SIZE: int = MapGenerator.SIZE
const ReliefMesh: GDScript = preload("res://src/build3d/relief_mesh.gd")

## 射線取樣與片段邊緣至少距離這麼遠，邊上的高度兩邊都算對
const CLEAR: float = 0.03

const PIT: Dictionary = {"type": "pit", "rect": [2, 2, 3, 3], "depth": 1.0, "ramps": ["S"]}
const DEEP: Dictionary = {"type": "pit", "rect": [2, 2, 4, 3], "depth": 1.4, "ramps": ["W", "E"], "steps": true}
const DAIS: Dictionary = {"type": "platform", "rect": [3, 3, 2, 2], "height": 0.9, "ramps": ["N", "E"]}
const TILT: Dictionary = {"type": "platform", "rect": [3, 2, 1, 3], "height": 0.4, "ramps": ["W", "E"], "run": 4.0}
const POOL: Dictionary = {"type": "pit", "rect": [2, 2, 3, 3], "depth": 1.2, "ramps": ["S"], "fill": "water"}


func _level() -> Dictionary:
	return LevelData.level("L0")


## 整個 chunk 四個 8×8 房間，relief 放在西北那間。
func _plan(features: Array, turn: int = 0, layout: String = "empty") -> ChunkPlan:
	var plan: ChunkPlan = ChunkPlan.new()
	plan.cells.resize(SIZE * SIZE)
	for i: int in 4:
		var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
		room.rect = Rect2i(i % 2 * 8, i / 2 * 8, 8, 8)
		room.template = {"footprint": [8.0, 8.0]}
		if i == 0:
			room.template["relief"] = features
			room.template["layout"] = layout
			room.rotation = turn
		plan.rooms.append(room)
		for z: int in room.rect.size.y:
			for x: int in room.rect.size.x:
				plan.cells[(room.rect.position.y + z) * SIZE + room.rect.position.x + x] = i
	return plan


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _add(node: Node3D) -> void:
	_tree().root.add_child(node)
	for i: int in 2:
		await _tree().physics_frame


func _remove(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.free()


## 往下打到的高度；打不到回傳 INF。
func _ground(chunk: Node3D, point: Vector2) -> float:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(point.x, 2.5, point.y), Vector3(point.x, -4.0, point.y), 1)
	var hit: Dictionary = chunk.get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else INF


func _near_edge(pieces: Array[Dictionary], point: Vector2) -> bool:
	for piece: Dictionary in pieces:
		var rect: Rect2 = piece["rect"]
		if rect.grow(CLEAR).has_point(point) and not rect.grow(-CLEAR).has_point(point):
			return true
	return false


## 西北房間裡的取樣點，避開片段邊緣。
func _samples(plan: ChunkPlan) -> PackedVector2Array:
	var pieces: Array[Dictionary] = RoomRelief.pieces(plan.rooms[0], _level())
	var out: PackedVector2Array = PackedVector2Array()
	var cell: float = _level()["cell_size"]
	for j: int in 64:
		for i: int in 64:
			var point: Vector2 = Vector2(i + 0.37, j + 0.61) * (8 * cell / 64.0)
			if not _near_edge(pieces, point):
				out.append(point)
	return out


func test_collision_follows_height_at() -> String:
	var level: Dictionary = _level()
	var look: LevelLook = LevelLook.create(level)
	for features: Array in [[PIT], [DEEP], [DAIS], [TILT], [POOL]]:
		for turn: int in 4:
			var plan: ChunkPlan = _plan(features, turn)
			var chunk: Node3D = RoomBuilder.build(plan, level, look)
			await _add(chunk)
			var wrong: String = ""
			for point: Vector2 in _samples(plan):
				var expected: float = RoomRelief.height_at(plan, level, point)
				var got: float = _ground(chunk, point)
				if absf(got - expected) > 0.02:
					wrong = "%s 轉 %d 在 %s 碰撞高 %.2f，應為 %.2f" % [features[0]["type"], turn, point, got, expected]
					break
			_remove(chunk)
			if not wrong.is_empty():
				return wrong
	return ""


## 網格裡構成地形的三角形：天花板沒有碰撞，收邊條只是裝飾。
func _triangles(chunk: Node3D) -> PackedVector3Array:
	var mesh: ArrayMesh = (chunk.get_node("Mesh") as MeshInstance3D).mesh
	var out: PackedVector3Array = PackedVector3Array()
	for s: int in mesh.get_surface_count():
		if mesh.surface_get_name(s) in ["ceiling", "trim"]:
			continue
		var arrays: Array = mesh.surface_get_arrays(s)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			out.append(vertices[index])
	return out


## 正面朝著射線來向、最近的那個交點距離；沒有交點回傳 INF。
func _mesh_distance(triangles: PackedVector3Array, from: Vector3, dir: Vector3) -> float:
	var nearest: float = INF
	for i: int in range(0, triangles.size(), 3):
		# Godot 順時針為正面：朝向是 (c - a) × (b - a)
		var facing: Vector3 = (triangles[i + 2] - triangles[i]).cross(triangles[i + 1] - triangles[i])
		if facing.dot(dir) >= 0.0:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, triangles[i], triangles[i + 1], triangles[i + 2])
		if hit != null:
			nearest = minf(nearest, from.distance_to(hit))
	return nearest


## 從坑裡、台外往各方向看，看到的面要和撞到的位置一致：沒有破洞、面沒有朝錯邊。
func test_mesh_matches_collision() -> String:
	var level: Dictionary = _level()
	var look: LevelLook = LevelLook.create(level)
	var cell: float = level["cell_size"]
	for features: Array in [[PIT], [DAIS], [TILT]]:
		var plan: ChunkPlan = _plan(features, 1)
		var chunk: Node3D = RoomBuilder.build(plan, level, look)
		await _add(chunk)
		var triangles: PackedVector3Array = _triangles(chunk)
		var space: PhysicsDirectSpaceState3D = chunk.get_world_3d().direct_space_state
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 7
		var wrong: String = ""
		for i: int in 400:
			var spot: Vector2 = Vector2(rng.randf_range(0.5, 7.5), rng.randf_range(0.5, 7.5)) * cell
			var from: Vector3 = Vector3(spot.x, RoomRelief.height_at(plan, level, spot) + rng.randf_range(0.06, 0.8), spot.y)
			var dir: Vector3 = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1.0, 0.05), rng.randf_range(-1, 1)).normalized()
			var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, 1)
			var hit: Dictionary = space.intersect_ray(query)
			if hit.is_empty():
				continue
			var expected: float = from.distance_to(hit["position"])
			var got: float = _mesh_distance(triangles, from, dir)
			if absf(got - expected) > 0.05:
				wrong = "%s：從 %s 往 %s，網格 %.2f、碰撞 %.2f" % [features[0]["type"], from, dir, got, expected]
				break
		_remove(chunk)
		if not wrong.is_empty():
			return wrong
	return ""


func test_stairs_are_drawn_around_the_slope() -> String:
	var piece: Dictionary = {"rect": Rect2(4, 8, 2, 3.5), "from": -1.4, "to": 0.0, "dir": 1, "fill": ""}
	var treads: Array[Dictionary] = ReliefMesh.stairs(piece)
	var length: float = 0.0
	var previous: float = -1.4
	for i: int in treads.size():
		var tread: Dictionary = treads[i]
		var rect: Rect2 = tread["rect"]
		length += rect.size.x
		if tread["to"] - previous > ReliefMesh.STEP_RISE + 0.001 or tread["to"] < previous - 0.001:
			return "第 %d 階高度 %.2f，前一階 %.2f" % [i, tread["to"], previous]
		previous = tread["to"]
		# 斜坡穿過踏面：兩端與斜坡的差不超過半階
		for x: float in [rect.position.x, rect.end.x]:
			if absf(RoomRelief.sample(piece, Vector2(x, 9)) - tread["to"]) > ReliefMesh.STEP_RISE / 2.0 + 0.001:
				return "第 %d 階離斜坡太遠" % i
	if not is_equal_approx(length, 2.0) or not is_equal_approx(previous, 0.0):
		return "踏面總長 %.2f、最高階 %.2f" % [length, previous]
	return ""


func test_floor_rects_cover_everything_but_the_relief() -> String:
	var level: Dictionary = _level()
	var plan: ChunkPlan = _plan([PIT, TILT.merged({"rect": [6, 2, 1, 3], "run": 1.5}, true)])
	var ground: ReliefMesh.Ground = ReliefMesh.collect(plan, level)
	var side: float = SIZE * float(level["cell_size"])
	var covered: float = 0.0
	var floors: Array[Rect2] = ground.floor_rects(side)
	for i: int in floors.size():
		covered += floors[i].get_area()
		for j: int in i:
			if floors[i].intersection(floors[j]).get_area() > 0.001:
				return "地板矩形重疊"
	for piece: Dictionary in RoomRelief.pieces(plan.rooms[0], level):
		covered += (piece["rect"] as Rect2).get_area()
		for floor_rect: Rect2 in floors:
			if floor_rect.intersection(piece["rect"]).get_area() > 0.001:
				return "地板蓋住了高低差"
	return "" if absf(covered - side * side) < 0.1 else "面積 %.1f，應為 %.1f" % [covered, side * side]


func test_pillars_reach_the_pit_floor() -> String:
	var level: Dictionary = _level()
	var pit: Dictionary = {"type": "pit", "rect": [1, 1, 6, 6], "depth": 1.0, "ramps": ["S"]}
	var below: int = 0
	var above: int = 0
	for box: WallBoxes.Box in WallBoxes.obstacles(_plan([pit], 0, "pillars"), level):
		var area: Rect2 = Rect2(box.aabb.position.x, box.aabb.position.z, box.aabb.size.x, box.aabb.size.z)
		var inside: bool = area.intersects(Rect2(4, 4, 24, 24))
		if inside and is_equal_approx(box.aabb.position.y, -1.0) and is_equal_approx(box.aabb.end.y, 3.2):
			below += 1
		elif not inside and is_zero_approx(box.aabb.position.y):
			above += 1
		else:
			return "柱子高度錯誤 %s" % box.aabb
	return "" if below > 0 else "下沉區裡沒有柱子"


func test_relief_chunk_stays_within_budget() -> String:
	var level: Dictionary = _level()
	var chunk: Node3D = RoomBuilder.build(_plan([DEEP.merged({"rect": [1, 1, 3, 3]}, true), DAIS.merged({"rect": [5, 5, 1, 1], "steps": true, "ramps": ["N", "W"]}, true)]), level, LevelLook.create(level))
	var mesh: Mesh = (chunk.get_node("Mesh") as MeshInstance3D).mesh
	var surfaces: int = mesh.get_surface_count()
	var triangles: int = 0
	for s: int in surfaces:
		triangles += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	chunk.free()
	return "" if surfaces <= 6 and triangles < 30000 else "surface %d、三角形 %d" % [surfaces, triangles]
