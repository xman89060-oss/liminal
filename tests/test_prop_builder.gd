extends RefCounted

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")

const SEEDS: Array[int] = [1, 20261229]
## 每個世界、每個種子抽查的 chunk 邊長
const SPAN: int = 3
## chunk 總預算 3 萬，牆、地、頂也要用
const TRIANGLE_BUDGET: int = 20000


func _chunks(level_id: String) -> Array[ChunkPlan]:
	var out: Array[ChunkPlan] = []
	for world_seed: int in SEEDS:
		var generator: MapGenerator = LevelData.generator(world_seed, level_id)
		for z: int in SPAN:
			for x: int in SPAN:
				out.append(generator.generate(Vector2i(x * 3 - 3, z * 3 - 3)))
	return out


## 只含一個指定房間的 chunk，四面各開一個指定類型的開口。
func _single(level_id: String, room_id: String, opening: String = "") -> ChunkPlan:
	var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	for template: Dictionary in LevelData.rooms(level_id):
		if template["id"] == room_id:
			room.template = template
	var footprint: Array = room.template["footprint"]
	room.rect = Rect2i(1, 1, int(footprint[0]), int(footprint[1]))
	room.seed = 12345
	var plan: ChunkPlan = ChunkPlan.new()
	plan.rooms.append(room)
	if not opening.is_empty():
		plan.openings[Vector3i(1, 1, MapGenerator.N)] = opening
		plan.openings[Vector3i(1, 1, MapGenerator.W)] = opening
		plan.openings[Vector3i(room.rect.end.x - 1, room.rect.end.y - 1, MapGenerator.S)] = opening
		plan.openings[Vector3i(room.rect.end.x - 1, room.rect.end.y - 1, MapGenerator.E)] = opening
	return plan


func _furnished_rooms() -> Array:
	var out: Array = []
	for level_id: String in LevelData.ids():
		for template: Dictionary in LevelData.rooms(level_id):
			var plan: ChunkPlan = _single(level_id, template["id"])
			if not PropBuilder.collect(plan, LevelData.level(level_id)).solids.is_empty():
				out.append([level_id, template["id"]])
	return out


## 開口兩側、人走得過去的範圍（公尺）。
func _doorway(opening: Vector3i, type: String, cell: float) -> AABB:
	var width: float = minf(1.2, cell * 0.6) if type == "door" else cell * (0.8 if type == "open" else 1.0)
	var depth: float = 0.6
	var middle: Vector2 = (Vector2(opening.x, opening.y) + Vector2(0.5, 0.5) + Vector2(MapGenerator.STEP[opening.z]) * 0.5) * cell
	var size: Vector2 = Vector2(width, depth * 2) if opening.z % 2 == 0 else Vector2(depth * 2, width)
	# 邊角各讓 0.3 m：玩家半徑之內貼著門框走不到
	size -= Vector2(0.6, 0) if opening.z % 2 == 0 else Vector2(0, 0.6)
	return AABB(Vector3(middle.x - size.x / 2, 0.1, middle.y - size.y / 2), Vector3(size.x, 1.0, size.y))


func _blocked(batch: PropBatch, plan: ChunkPlan, cell: float) -> String:
	for opening: Vector3i in plan.openings:
		var zone: AABB = _doorway(opening, plan.openings[opening], cell)
		for box: AABB in batch.solids:
			if box.intersects(zone):
				return "開口 %s 被 %s 擋住" % [opening, box]
	return ""


func test_same_plan_gives_same_props() -> String:
	for level_id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(level_id)
		var first: Array[ChunkPlan] = _chunks(level_id)
		var again: Array[ChunkPlan] = _chunks(level_id)
		again.reverse()
		for i: int in first.size():
			var a: PropBatch = PropBuilder.collect(first[i], level)
			var b: PropBatch = PropBuilder.collect(again[again.size() - 1 - i], level)
			if a.solids != b.solids or a.triangle_count() != b.triangle_count():
				return "%s 兩次生成不同" % level_id
			for surface: String in a.surfaces:
				if a.surfaces[surface].vertices != b.surfaces[surface].vertices:
					return "%s 兩次生成的頂點不同" % level_id
	return ""


func test_doorways_stay_clear_and_budget_holds() -> String:
	for level_id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(level_id)
		for plan: ChunkPlan in _chunks(level_id):
			var batch: PropBatch = PropBuilder.collect(plan, level)
			var problem: String = _blocked(batch, plan, level["cell_size"])
			if not problem.is_empty():
				return "%s %s %s" % [level_id, plan.coord, problem]
			if batch.triangle_count() > TRIANGLE_BUDGET:
				return "%s %s 三角形太多：%d" % [level_id, plan.coord, batch.triangle_count()]
			# 黑板板面是唯一多出來的材質，只出現在有教室的 chunk
			if batch.surfaces.size() - int(batch.surfaces.has("board")) > 2:
				return "%s 用了太多材質" % level_id
	return ""


func test_every_furnished_room_keeps_doorways_clear() -> String:
	var rooms: Array = _furnished_rooms()
	if rooms.size() < 15:
		return "有家具的房間太少：%d" % rooms.size()
	for entry: Array in rooms:
		var level: Dictionary = LevelData.level(entry[0])
		for opening: String in ["door", "open", "wide"]:
			var plan: ChunkPlan = _single(entry[0], entry[1], opening)
			var problem: String = _blocked(PropBuilder.collect(plan, level), plan, level["cell_size"])
			if not problem.is_empty():
				return "%s（%s）%s" % [entry[1], opening, problem]
	return ""


func test_layout_obstacles_have_collision_and_room_to_walk() -> String:
	for entry: Array in _furnished_rooms():
		var level: Dictionary = LevelData.level(entry[0])
		var cell: float = level["cell_size"]
		var plan: ChunkPlan = _single(entry[0], entry[1])
		var room: ChunkPlan.PlacedRoom = plan.rooms[0]
		var layout: String = room.template.get("layout", "empty")
		if layout != "blocks" and layout != "aisles":
			continue
		var batch: PropBatch = PropBuilder.collect(plan, level)
		var rects: Array[Rect2] = RoomLayout.build(room)
		if batch.solids.size() < rects.size():
			return "%s 有障礙物沒有碰撞" % entry[1]
		for i: int in rects.size():
			var box: AABB = batch.solids[i]
			var flat: Rect2 = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			var rect: Rect2 = Rect2(rects[i].position * cell, rects[i].size * cell)
			if box.size.y < 0.99 or not flat.intersects(rect):
				return "%s 碰撞盒位置或高度不對" % entry[1]
			if layout == "aisles":
				if not rect.grow(0.01).encloses(flat):
					return "%s 超出長條範圍" % entry[1]
				continue
			var at: Vector2i = Vector2i(rects[i].get_center().floor())
			var inside: Rect2 = Rect2(Vector2(at) * cell, Vector2(cell, cell)).grow(-PropBuilder.INNER_MARGIN + 0.01)
			if not inside.encloses(flat):
				return "%s 沒有留走道" % entry[1]
	return ""


func test_faces_point_outward() -> String:
	var batch: PropBatch = PropBatch.new()
	batch.place(Vector3(3, 0, 4), 1)
	batch.box(Vector3(0, 2, -1), Vector3(1, 0.2, 0.5))
	batch.plate(Vector3(0, 1, 0), Vector2(0.4, 0.2), -1)
	batch.pipe(Vector3(-1, 1, 0), Vector3(1, 1, 0), 0.3, 6, "prop", true)
	batch.pipe(Vector3(0, 0, 0), Vector3(0, 1, 0), 0.3, 6)
	# 上緣倒角、整圈圓角（在視線上方與下方）、旋轉體與布簾
	batch.soft(Vector3(1, 0.5, 0), Vector3(0.8, 0.05, 0.5))
	batch.soft(Vector3(1, 0.8, 1), Vector3(0.6, 0.3, 0.5), "prop", 0.06)
	batch.soft(Vector3(1, 2.4, 1), Vector3(0.6, 0.3, 0.5), "prop", 0.06)
	batch.ring(Vector3(0, 1, 2), Vector3.RIGHT, 0.2, 0.05, 0.1, 8)
	batch.torus(Vector3(0, 1, 3), Vector3.BACK, 0.2, 0.03, 10, 5)
	batch.lathe(Vector3(2, 0, 0), PackedVector2Array([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.1, 0.4), Vector2(0, 0.5)]), 8)
	batch.pleats(Vector3(0, 1, 4), Vector2(1.0, 1.6))
	batch.drape(Vector3(3, 0, 3), 0.5, 0.75)
	for surface: PropBatch.Surface in batch.surfaces.values():
		for i: int in range(0, surface.indices.size(), 3):
			var a: Vector3 = surface.vertices[surface.indices[i]]
			var b: Vector3 = surface.vertices[surface.indices[i + 1]]
			var c: Vector3 = surface.vertices[surface.indices[i + 2]]
			# Godot 的正面為順時針
			if (c - a).cross(b - a).dot(surface.normals[surface.indices[i]]) <= 0.0:
				return "第 %d 個三角形朝內" % (i / 3)
		for normal: Vector3 in surface.normals:
			if not normal.is_normalized():
				return "法線長度不是 1：%s" % normal
	batch = PropBatch.new()
	batch.solid(Vector3.ZERO, Vector3.ONE)
	batch.solids.clear()
	batch.place(Vector3.ZERO, 1)
	batch.solid(Vector3(0, 0.5, -1), Vector3(2, 1, 1))
	if not batch.solids[0].get_center().is_equal_approx(Vector3(1, 0.5, 0)) or not batch.solids[0].size.is_equal_approx(Vector3(1, 1, 2)):
		return "轉向後碰撞盒不對：%s" % batch.solids[0]
	return ""


func test_build_returns_nodes_or_null() -> String:
	var level: Dictionary = LevelData.level("L5")
	var look: LevelLook = LevelLook.create(level)
	if PropBuilder.build(_single("L5", "L5_filler"), level, look) != null:
		return "沒有內容時應回傳 null"
	var root: Node3D = PropBuilder.build(_single("L5", "L5_open_plan"), level, look)
	if root == null:
		return "辦公室應該有家具"
	var meshes: int = 0
	var shapes: int = 0
	var problem: String = ""
	for child: Node in root.get_children():
		if child is MeshInstance3D:
			meshes += 1
			if child.mesh.surface_get_material(0) == null:
				problem = "網格沒有材質"
		elif child is StaticBody3D:
			shapes = child.get_child_count()
			if child.collision_layer != 1:
				problem = "碰撞層不對"
	root.free()
	if problem.is_empty() and (meshes == 0 or meshes > 2 or shapes == 0):
		problem = "網格 %d 個、碰撞盒 %d 個" % [meshes, shapes]
	return problem


## 碰撞不可隨畫法改變，否則開口的保證只在其中一種畫法成立。
func test_plain_and_fine_share_collision() -> String:
	for entry: Array in _furnished_rooms():
		var level: Dictionary = LevelData.level(entry[0])
		var plan: ChunkPlan = _single(entry[0], entry[1])
		var fine: PropBatch = PropBatch.new()
		var plain: PropBatch = PropBatch.new()
		plain.fine = false
		PropBuilder._furnish(fine, plan, 0, level)
		PropBuilder._furnish(plain, plan, 0, level)
		if fine.solids != plain.solids:
			return "%s 兩種畫法的碰撞盒不同" % entry[1]
		if plain.triangle_count() > fine.triangle_count():
			return "%s 省料畫法反而比較多三角形" % entry[1]
	return ""


## 擠滿鍋爐房的 chunk：超過額度的房間改用省料畫法，其餘仍是細緻的。
func test_dense_chunk_stays_in_budget() -> String:
	var level: Dictionary = LevelData.level("L2")
	var plan: ChunkPlan = ChunkPlan.new()
	var template: Dictionary = _single("L2", "L2_boiler_rows").rooms[0].template
	for i: int in 9:
		var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
		room.template = template
		room.seed = i
		room.rect = Rect2i(Vector2i(i % 3, i / 3) * 5, Vector2i(int(template["footprint"][0]), int(template["footprint"][1])))
		plan.rooms.append(room)
	var fine: PropBatch = PropBatch.new()
	var plain: PropBatch = PropBatch.new()
	plain.fine = false
	for i: int in plan.rooms.size():
		PropBuilder._furnish(fine, plan, i, level)
		PropBuilder._furnish(plain, plan, i, level)
	if fine.triangle_count() <= PropBuilder.DETAIL_LIMIT:
		return "測試用的 chunk 不夠擠：%d" % fine.triangle_count()
	var mixed: PropBatch = PropBuilder.collect(plan, level)
	if mixed.triangle_count() > PropBuilder.DETAIL_LIMIT or mixed.triangle_count() <= plain.triangle_count():
		return "三角形 %d（省料 %d）" % [mixed.triangle_count(), plain.triangle_count()]
	if mixed.solids.size() != plain.solids.size():
		return "改畫法時碰撞盒被多算或漏掉：%d／%d" % [mixed.solids.size(), plain.solids.size()]
	for surface: PropBatch.Surface in mixed.surfaces.values():
		if surface.vertices.size() != surface.normals.size():
			return "頂點與法線數量不同"
		for index: int in surface.indices:
			if index >= surface.vertices.size():
				return "退回後索引超出範圍"
	return ""


## 門牌與線索畫在牆上，靠牆的櫃架不可擋住。
func test_wall_fixtures_leave_clues_visible() -> String:
	var plate_bottom: float = ClueBuilder.PLATE_HEIGHT - ClueBuilder.PLATE_DIGIT
	for entry: Array in [["L1", "L1_lockers"], ["L4", "L4_linen"], ["L6", "L6_hall_lockers"], ["L7", "L7_supply"]]:
		var level: Dictionary = LevelData.level(entry[0])
		var plan: ChunkPlan = _single(entry[0], entry[1])
		var solids: Array[AABB] = PropBuilder.collect(plan, level).solids
		if solids.is_empty():
			return "%s 沒有櫃架" % entry[1]
		for box: AABB in solids:
			if box.end.y > plate_bottom:
				return "%s 高到擋住門牌：%.2f" % [entry[1], box.end.y]
		plan.clue_room = 0
		plan.clue = "column"
		if not PropBuilder.collect(plan, level).solids.is_empty():
			return "%s 是線索房間時不可有靠牆櫃架" % entry[1]
	return ""


## 牆厚由 RoomBuilder 決定，靠牆的櫃架不可插進牆裡。
func test_wall_fixtures_stay_out_of_walls() -> String:
	for level_id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(level_id)
		for plan: ChunkPlan in _chunks(level_id):
			var walls: Array[WallBoxes.Box] = WallBoxes.walls(plan, level)
			for box: AABB in PropBuilder.collect(plan, level).solids:
				for wall: WallBoxes.Box in walls:
					if box.intersects(wall.aabb):
						return "%s %s 家具 %s 插進牆 %s" % [level_id, plan.coord, box, wall.aabb]
	return ""
