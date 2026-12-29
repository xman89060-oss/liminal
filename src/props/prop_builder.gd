class_name PropBuilder
extends RefCounted
## 一個 chunk 的家具與設備。`blocks`、`aisles` 的位置取自 RoomLayout，樣式由房間 id 的關鍵字決定；
## 置物櫃、靠牆架與管線這類沒有 layout 的設備也依房間 id 加入。
## 布簾、屏風與黑板由模板 params 開啟。
## 碰撞保證不堵住開口，也不把房間切開。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")
const PropFurniture: GDScript = preload("res://src/props/prop_furniture.gd")
const PropRows: GDScript = preload("res://src/props/prop_rows.gd")
const PropFixtures: GDScript = preload("res://src/props/prop_fixtures.gd")
const PropPlumbing: GDScript = preload("res://src/props/prop_plumbing.gd")
const PropCurtains: GDScript = preload("res://src/props/prop_curtains.gd")
const PropBoard: GDScript = preload("res://src/props/prop_board.gd")

## 家具與牆（房間外緣）、與房內相鄰格子邊界的最小距離
const WALL_MARGIN: float = 0.8
const INNER_MARGIN: float = 0.4

## 一個 chunk 的家具三角形上限（chunk 總預算 3 萬，牆、地、頂最多約用 1 萬）
const DETAIL_LIMIT: int = 19500

## `blocks`：id 關鍵字 -> [樣式, 占地（寬, 深）公尺]。沒對到的用一桌一椅。
const BLOCK_STYLES: Array = [
	["guest_room", "bed", Vector2(1.1, 2.0)],
	["suite", "bed", Vector2(1.1, 2.0)],
	["ward", "ward_bed", Vector2(1.5, 2.2)],
	["exam", "exam_bed", Vector2(1.3, 1.8)],
	["wide_hall", "gurney", Vector2(0.75, 1.9)],
	["waiting", "waiting_chairs", Vector2(1.8, 0.6)],
	["classroom", "school_desks", Vector2(1.6, 1.1)],
	["cafeteria", "dining_table", Vector2(2.4, 1.5)],
	["ballroom", "banquet_table", Vector2(1.6, 1.6)],
	["lounge", "armchair", Vector2(0.95, 0.9)],
	["break", "break_table", Vector2(1.6, 0.7)],
	["manager", "manager_desk", Vector2(1.9, 1.6)],
	["open_plan", "office_desk", Vector2(1.5, 1.4)],
]
const DEFAULT_BLOCK: Array = ["", "table", Vector2(1.2, 1.3)]
## `aisles`：id 關鍵字 -> 樣式。沒對到的用空貨架。
const ROW_STYLES: Dictionary = {"library": "bookshelf", "archive": "cabinets", "boiler": "boiler", "meeting": "meeting_table", "auditorium": "seats"}
## 沿實牆擺放：id 關鍵字 -> 樣式
const WALL_STYLES: Dictionary = {"hall_lockers": "broken_lockers", "lockers": "lockers", "linen": "linen_shelf", "supply": "supply_shelf"}


static func build(plan: ChunkPlan, level: Dictionary, look: LevelLook) -> Node3D:
	var batch: PropBatch = collect(plan, level)
	if batch.surfaces.is_empty():
		return null
	var root: Node3D = Node3D.new()
	root.name = "Props"
	for surface: String in batch.surfaces:
		root.add_child(_mesh_instance(batch.surfaces[surface], surface, look))
	if not batch.solids.is_empty():
		root.add_child(_body(batch.solids))
	return root


## 只算幾何與碰撞盒，不建立節點。
## 細緻畫法不超過三角形預算時才用：先量出每間房省料畫法的底價，剩下的額度再逐間升級，
## 有家具的房間優先，填空的房間（多半只有管線）最後。
static func collect(plan: ChunkPlan, level: Dictionary) -> PropBatch:
	var plain: PropBatch = PropBatch.new()
	plain.fine = false
	plain.counting = true
	var costs: PackedInt32Array = PackedInt32Array()
	for index: int in plan.rooms.size():
		var before: int = plain.triangle_count()
		_furnish(plain, plan, index, level)
		costs.append(plain.triangle_count() - before)
	var spare: int = DETAIL_LIMIT - plain.triangle_count()
	var order: Array = range(plan.rooms.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var late_a: bool = plan.rooms[a].has_tag("filler")
		var late_b: bool = plan.rooms[b].has_tag("filler")
		return a < b if late_a == late_b else late_b)
	var batch: PropBatch = PropBatch.new()
	# 房間 id -> 上次放不下時多花的三角形；同樣的房間不必再試
	var too_big: Dictionary = {}
	for index: int in order:
		var id: String = plan.rooms[index].template.get("id", "")
		var mark: Dictionary = batch.mark()
		var before: int = batch.triangle_count()
		batch.fine = spare > 0 and too_big.get(id, 0) <= spare
		_furnish(batch, plan, index, level)
		if not batch.fine:
			continue
		var extra: int = batch.triangle_count() - before - costs[index]
		if extra <= spare:
			spare -= extra
			continue
		too_big[id] = extra
		batch.rewind(mark)
		batch.fine = false
		_furnish(batch, plan, index, level)
	return batch


static func _furnish(batch: PropBatch, plan: ChunkPlan, index: int, level: Dictionary) -> void:
	var room: ChunkPlan.PlacedRoom = plan.rooms[index]
	if index == plan.passage_room or room.has_tag("passage"):
		return
	var id: String = room.template.get("id", "")
	var random: RandomNumberGenerator = MapRandom.rng([room.seed, "props"])
	match room.template.get("layout", "empty"):
		"blocks":
			_blocks(batch, room, level, id)
		"aisles":
			_aisles(batch, room, level, id, random)
	if "one_desk" in id:
		_one_desk(batch, room, level)
	PropCurtains.build(batch, room, level)
	# 線索房間的牆要留給牆上的字
	if index != plan.clue_room:
		_wall_fixtures(batch, plan, room, level, id, random)
		if room.template.get("params", {}).get("blackboard", false):
			PropBoard.place(batch, plan, room, level, MapRandom.rng([room.seed, "board"]))
	if level.get("id", "") == "L2" and not "silent" in id:
		var crossing: bool = "junction" in id or "valve" in id
		PropPlumbing.pipes(batch, room, level["cell_size"], level["height"], crossing, random)


static func _blocks(batch: PropBatch, room: ChunkPlan.PlacedRoom, level: Dictionary, id: String) -> void:
	var cell: float = level["cell_size"]
	var style: Array = DEFAULT_BLOCK
	for entry: Array in BLOCK_STYLES:
		if entry[0] in id:
			style = entry
			break
	for rect: Rect2 in RoomLayout.build(room):
		var at: Vector2i = Vector2i(rect.get_center().floor())
		var facing: int = _facing(style[1], room, at)
		_put(batch, style[1], style[2], _allowed(room, at, cell), (Vector2(at) + Vector2(0.5, 0.5)) * cell, facing)


## 家具正面方向。大多整間一致，只有休息區的椅子各自面向最近的牆。
static func _facing(style: String, room: ChunkPlan.PlacedRoom, at: Vector2i) -> int:
	match style:
		"gurney":
			return 0 if room.rect.size.y > room.rect.size.x else 1
		"school_desks":
			return (room.rotation + 2) % 4
		"armchair":
			var gaps: Array[int] = [at.y - room.rect.position.y, room.rect.end.x - 1 - at.x, room.rect.end.y - 1 - at.y, at.x - room.rect.position.x]
			var best: int = room.rotation
			for i: int in 4:
				if gaps[i] < gaps[best]:
					best = i
			return best
	return room.rotation


## 該格子中可以放家具的範圍（公尺）。
static func _allowed(room: ChunkPlan.PlacedRoom, at: Vector2i, cell: float) -> Rect2:
	var west: float = WALL_MARGIN if at.x == room.rect.position.x else INNER_MARGIN
	var north: float = WALL_MARGIN if at.y == room.rect.position.y else INNER_MARGIN
	var east: float = WALL_MARGIN if at.x == room.rect.end.x - 1 else INNER_MARGIN
	var south: float = WALL_MARGIN if at.y == room.rect.end.y - 1 else INNER_MARGIN
	return Rect2(Vector2(at) * cell + Vector2(west, north), Vector2(cell - west - east, cell - north - south))


## size 為家具自身座標的寬、深；放不下就縮小，再往允許範圍內靠。
static func _put(batch: PropBatch, style: String, size: Vector2, allowed: Rect2, center: Vector2, facing: int) -> void:
	var turned: bool = facing % 2 == 1
	var world: Vector2 = Vector2(size.y, size.x) if turned else size
	world = world.min(allowed.size)
	center = center.clamp(allowed.position + world * 0.5, allowed.end - world * 0.5)
	var local: Vector2 = Vector2(world.y, world.x) if turned else world
	batch.place(Vector3(center.x, 0, center.y), facing)
	var height: float = PropFurniture.build(style, batch, local)
	batch.solid(Vector3(0, height * 0.5, 0), Vector3(local.x, height, local.y))


static func _aisles(batch: PropBatch, room: ChunkPlan.PlacedRoom, level: Dictionary, id: String, random: RandomNumberGenerator) -> void:
	var cell: float = level["cell_size"]
	var ceiling: float = float(level["height"]) * float(room.template.get("height_scale", 1.0))
	var style: String = "rack"
	for key: String in ROW_STYLES:
		if key in id:
			style = ROW_STYLES[key]
	for rect: Rect2 in RoomLayout.build(room):
		var size: Vector2 = rect.size * cell
		var center: Vector2 = rect.get_center() * cell
		var turned: bool = room.rect.size.x < room.rect.size.y
		var length: float = size.y if turned else size.x
		var width: float = size.x if turned else size.y
		var facing: int = (1 if turned else 0) + (2 if room.rotation >= 2 else 0)
		batch.place(Vector3(center.x, 0, center.y), facing)
		var height: float = PropRows.build(style, batch, length, width, ceiling, random)
		batch.solid(Vector3(0, height * 0.5, 0), Vector3(length, height, width))


static func _one_desk(batch: PropBatch, room: ChunkPlan.PlacedRoom, level: Dictionary) -> void:
	var cell: float = level["cell_size"]
	var at: Vector2i = room.rect.position + room.rect.size / 2
	_put(batch, "lamp_desk", Vector2(1.5, 1.4), _allowed(room, at, cell), (Vector2(at) + Vector2(0.5, 0.5)) * cell, room.rotation)


static func _wall_fixtures(batch: PropBatch, plan: ChunkPlan, room: ChunkPlan.PlacedRoom, level: Dictionary, id: String, random: RandomNumberGenerator) -> void:
	var style: String = ""
	for key: String in WALL_STYLES:
		if key in id:
			style = WALL_STYLES[key]
			break
	var valve: bool = "valve" in id
	if style.is_empty() and not valve:
		return
	var cell: float = level["cell_size"]
	var runs: Array[Dictionary] = PropFixtures.wall_runs(plan, room, cell)
	var inner: Array[Rect2] = RoomLayout.build(room)
	if valve:
		_valve(batch, runs, level["height"])
		return
	for run: Dictionary in runs:
		var length: float = run["length"]
		batch.place(run["origin"], run["facing"])
		# 隔間牆頂到外牆的地方不放，避免穿模
		if not _hits(batch, inner, cell, length):
			_solid_on_wall(batch, length, PropFixtures.build(style, batch, length, random))


## 放在最長那段牆的一端：牆中央留給門牌。
static func _valve(batch: PropBatch, runs: Array[Dictionary], ceiling: float) -> void:
	if runs.is_empty():
		return
	var best: Dictionary = runs[0]
	for run: Dictionary in runs:
		if run["length"] > best["length"]:
			best = run
	batch.place(best["origin"], best["facing"])
	batch.push(Vector3(maxf(0.0, best["length"] * 0.5 - 0.22), 0, 0))
	_solid_on_wall(batch, 0.44, PropPlumbing.valve(batch, ceiling))


static func _solid_on_wall(batch: PropBatch, length: float, made: Dictionary) -> void:
	var depth: float = made["depth"]
	batch.solid(Vector3(0, made["height"] * 0.5, -PropFixtures.WALL_GAP - depth * 0.5), Vector3(length, made["height"], depth))


static func _hits(batch: PropBatch, inner: Array[Rect2], cell: float, length: float) -> bool:
	if inner.is_empty():
		return false
	batch.solid(Vector3(0, 0.5, -0.35), Vector3(length, 1.0, 0.45))
	var probe: AABB = batch.solids.pop_back()
	var flat: Rect2 = Rect2(probe.position.x, probe.position.z, probe.size.x, probe.size.z)
	for rect: Rect2 in inner:
		if flat.intersects(Rect2(rect.position * cell, rect.size * cell)):
			return true
	return false


static func _mesh_instance(source: PropBatch.Surface, surface: String, look: LevelLook) -> MeshInstance3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = source.vertices
	arrays[Mesh.ARRAY_NORMAL] = source.normals
	arrays[Mesh.ARRAY_INDEX] = source.indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, PropBoard.material(look) if surface == PropBoard.SURFACE else look.material(surface))
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = surface.capitalize()
	instance.mesh = mesh
	return instance


static func _body(solids: Array[AABB]) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	var shapes: Dictionary = {}
	for box: AABB in solids:
		if not shapes.has(box.size):
			var made: BoxShape3D = BoxShape3D.new()
			made.size = box.size
			shapes[box.size] = made
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.shape = shapes[box.size]
		shape.position = box.get_center()
		body.add_child(shape)
	return body
