extends RefCounted
## 布簾隔間、屏風與黑板。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")
const PropBoard: GDScript = preload("res://src/props/prop_board.gd")
const PropCurtains: GDScript = preload("res://src/props/prop_curtains.gd")

const CURTAIN_ROOMS: Array[String] = ["L7_curtain_maze", "L7_screen_hall"]
const BOARD_ROOMS: Array[String] = ["L6_classroom", "L6_classroom_empty", "L6_classroom_one_desk"]


func _room(level_id: String, room_id: String, turn: int, room_seed: int) -> ChunkPlan.PlacedRoom:
	var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	for template: Dictionary in LevelData.rooms(level_id):
		if template["id"] == room_id:
			room.template = template
	var footprint: Vector2i = Vector2i(int(room.template["footprint"][0]), int(room.template["footprint"][1]))
	room.rect = Rect2i(Vector2i(1, 1), footprint if turn % 2 == 0 else Vector2i(footprint.y, footprint.x))
	room.rotation = turn
	room.seed = room_seed
	return room


## 房間的每個 socket 都打開，是黑板與隔間最擠的情況。
func _plan(level_id: String, room_id: String, turn: int = 0, room_seed: int = 7) -> ChunkPlan:
	var room: ChunkPlan.PlacedRoom = _room(level_id, room_id, turn, room_seed)
	var plan: ChunkPlan = ChunkPlan.new()
	plan.rooms.append(room)
	# WallBoxes 需要每個 cell 都有房間：其餘全部算成另一間
	plan.rooms.append(ChunkPlan.PlacedRoom.new())
	plan.cells.resize(MapGenerator.SIZE * MapGenerator.SIZE)
	plan.cells.fill(1)
	for z: int in range(room.rect.position.y, room.rect.end.y):
		for x: int in range(room.rect.position.x, room.rect.end.x):
			plan.cells[z * MapGenerator.SIZE + x] = 0
	var depth: int = int(room.template["footprint"][1])
	var width: int = int(room.template["footprint"][0])
	for raw: String in room.template["sockets"]:
		var parts: PackedStringArray = raw.split(",")
		var cell: Vector2i = Vector2i(parts[0].to_int(), parts[1].to_int())
		var rows: int = depth
		var columns: int = width
		for i: int in turn:
			cell = Vector2i(rows - 1 - cell.y, cell.x)
			var held: int = rows
			rows = columns
			columns = held
		var direction: int = (["N", "E", "S", "W"].find(parts[2]) + turn) % 4
		plan.openings[Vector3i(1 + cell.x, 1 + cell.y, direction)] = parts[3] if parts.size() == 4 else "open"
	return plan


func test_curtain_rooms_hang_fabric_instead_of_walls() -> String:
	var level: Dictionary = LevelData.level("L7")
	for room_id: String in CURTAIN_ROOMS:
		var plan: ChunkPlan = _plan("L7", room_id)
		if not WallBoxes.obstacles(plan, level).is_empty():
			return "%s 仍然蓋了隔間牆" % room_id
		var lines: Array[PackedVector2Array] = PropCurtains.lines(plan.rooms[0], level["cell_size"])
		var batch: PropBatch = PropBuilder.collect(plan, level)
		if lines.is_empty() or batch.solids.size() != lines.size():
			return "%s 隔間 %d 道、碰撞盒 %d 個" % [room_id, lines.size(), batch.solids.size()]
	return ""


func test_curtains_and_screens_stay_out_of_walls() -> String:
	var level: Dictionary = LevelData.level("L7")
	for room_id: String in CURTAIN_ROOMS:
		for room_seed: int in 40:
			var plan: ChunkPlan = _plan("L7", room_id, room_seed % 4, room_seed)
			var walls: Array[WallBoxes.Box] = WallBoxes.walls(plan, level)
			for box: AABB in PropBuilder.collect(plan, level).solids:
				for wall: WallBoxes.Box in walls:
					if box.intersects(wall.aabb):
						return "%s 種子 %d：%s 插進牆 %s" % [room_id, room_seed, box, wall.aabb]
	return ""


func test_curtain_maze_never_cuts_the_room() -> String:
	var cell: float = LevelData.level("L7")["cell_size"]
	for room_seed: int in 60:
		var room: ChunkPlan.PlacedRoom = _room("L7", "L7_curtain_maze", room_seed % 4, room_seed)
		var closed: Dictionary = {}
		for line: PackedVector2Array in PropCurtains.lines(room, cell):
			# 隔間中點落在兩個 cell 的交界上
			var middle: Vector2 = (line[0] + line[1]) * 0.5 / cell
			if absf(middle.x - roundf(middle.x)) < 0.01:
				var x: int = roundi(middle.x)
				closed[[Vector2i(x - 1, floori(middle.y)), Vector2i(x, floori(middle.y))]] = true
			else:
				var y: int = roundi(middle.y)
				closed[[Vector2i(floori(middle.x), y - 1), Vector2i(floori(middle.x), y)]] = true
		var seen: Dictionary = {room.rect.position: true}
		var queue: Array[Vector2i] = [room.rect.position]
		while not queue.is_empty():
			var at: Vector2i = queue.pop_back()
			for step: Vector2i in MapGenerator.STEP:
				var next: Vector2i = at + step
				var pair: Array = [at, next] if at < next else [next, at]
				if room.rect.has_point(next) and not seen.has(next) and not closed.has(pair):
					seen[next] = true
					queue.append(next)
		if seen.size() != room.rect.size.x * room.rect.size.y:
			return "種子 %d 有走不到的格子" % room_seed
	return ""


func test_classrooms_get_a_board_on_the_front_wall() -> String:
	var level: Dictionary = LevelData.level("L6")
	var cell: float = level["cell_size"]
	for room_id: String in BOARD_ROOMS:
		for turn: int in 4:
			var plan: ChunkPlan = _plan("L6", room_id, turn)
			var batch: PropBatch = PropBuilder.collect(plan, level)
			if not batch.surfaces.has(PropBoard.SURFACE):
				return "%s 轉 %d 次沒有黑板" % [room_id, turn]
			var room: ChunkPlan.PlacedRoom = plan.rooms[0]
			var rect: Rect2 = Rect2(Vector2(room.rect.position) * cell, Vector2(room.rect.size) * cell)
			var front: Vector2 = Vector2(MapGenerator.STEP[turn])
			var wall: Vector2 = rect.get_center() + front * rect.size * 0.5
			for vertex: Vector3 in batch.surfaces[PropBoard.SURFACE].vertices:
				var inward: float = (wall - Vector2(vertex.x, vertex.z)).dot(front)
				# 牆厚一半是 0.1 m
				if inward < 0.1 or inward > 0.11 or not rect.has_point(Vector2(vertex.x, vertex.z)):
					return "%s 轉 %d 次黑板沒貼在正面牆上：%s" % [room_id, turn, vertex]
	return ""


func test_board_leaves_doorways_and_clue_walls_alone() -> String:
	var level: Dictionary = LevelData.level("L6")
	var plan: ChunkPlan = _plan("L6", "L6_classroom")
	# 兩端是門時，黑板兩側要留在門框外
	var half: float = PropBoard.free_width(plan, plan.rooms[0], level["cell_size"]) * 0.5
	if half <= 0.0 or half > 4.0 - WallBoxes.DOOR_WIDTH * 0.5 - 0.1:
		return "黑板寬度不對：%.2f" % (half * 2.0)
	plan.openings[Vector3i(2, 1, MapGenerator.N)] = "door"
	if PropBuilder.collect(plan, level).surfaces.has(PropBoard.SURFACE):
		return "正中間開門時不該有黑板"
	plan = _plan("L6", "L6_classroom_empty")
	plan.clue_room = 0
	plan.clue = "column"
	if PropBuilder.collect(plan, level).surfaces.has(PropBoard.SURFACE):
		return "線索房間的牆要留給字"
	return ""


func test_board_builds_with_the_look_of_the_wall() -> String:
	var level: Dictionary = LevelData.level("L6")
	var look: LevelLook = LevelLook.create(level)
	var root: Node3D = PropBuilder.build(_plan("L6", "L6_classroom_empty"), level, look)
	if root == null:
		return "空教室應該有黑板"
	var board: MeshInstance3D = root.get_node_or_null("Board")
	var problem: String = ""
	if board == null:
		problem = "沒有板面"
	else:
		var material: ShaderMaterial = board.mesh.surface_get_material(0) as ShaderMaterial
		if material == null or material.shader != (look.material("wall") as ShaderMaterial).shader:
			problem = "板面沒有沿用牆的 shader"
		elif material != PropBoard.material(look):
			problem = "板面材質沒有重用"
	root.free()
	return problem


func test_folded_panel_faces_both_ways() -> String:
	var batch: PropBatch = PropBatch.new()
	batch.place(Vector3(2, 0, 3), 1)
	batch.folded_panel(Vector3(0, 0.3, 0.05), Vector3(0.6, 0.3, -0.05), 1.4)
	var surface: PropBatch.Surface = batch.surfaces["prop"]
	var sides: Vector3 = Vector3.ZERO
	var front: int = 0
	for i: int in range(0, surface.indices.size(), 3):
		var a: Vector3 = surface.vertices[surface.indices[i]]
		var b: Vector3 = surface.vertices[surface.indices[i + 1]]
		var c: Vector3 = surface.vertices[surface.indices[i + 2]]
		var normal: Vector3 = surface.normals[surface.indices[i]]
		if (c - a).cross(b - a).dot(normal) <= 0.0:
			return "第 %d 個三角形朝內" % (i / 3)
		sides += normal
		front += 1 if normal.x > 0.0 else -1
	if front != 0 or sides.length() > 0.01:
		return "兩面不對稱：%s" % sides
	return ""
