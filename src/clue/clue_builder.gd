class_name ClueBuilder
extends RefCounted
## 門牌（顯示本 chunk 座標）與四種逃脫線索。全部是貼在牆面的薄片或地上的小物，沒有碰撞。
## 線索內容來自 EscapePlan，而 build() 的參數不含種子：
## 開始遊戲或換種子時要先呼叫 ClueBuilder.setup(world_seed)，否則只產生門牌。

const Strokes: GDScript = preload("res://src/clue/clue_strokes.gd")

## 牆厚的一半（cell 邊長的倍數），與 RoomBuilder 一致。
const WALL_HALF: float = RoomLayout.WALL / 2
## 薄片離牆面的距離，避免閃爍。
const LIFT: float = 0.006
const PLATE_HEIGHT: float = 1.7
const WRITING_HEIGHT: float = 1.45
const PLATE_DIGIT: float = 0.16
const WRITING_DIGIT: float = 0.3
const DOODLE_SIZE: float = 0.95
## 出口世界的小物從中心往外的範圍，整個要放在平地上
const TOKEN_REACH: float = 0.7

static var _escape: EscapePlan
static var _materials: Dictionary = {}
static var _looks: Dictionary = {}


static func setup(world_seed: int) -> void:
	_escape = LevelData.escape_plan(world_seed)
	# 建材質要數十毫秒，放在載入時做，漫遊中生成 chunk 才不會卡。
	_exit_look().material("floor")
	_exit_look().material("wall")


static func build(plan: ChunkPlan, level: Dictionary, _look: LevelLook) -> Node3D:
	var faces: Array[Vector3i] = wall_faces(plan)
	var root: Node3D = Node3D.new()
	root.name = "Clues"
	var taken: Array[Vector3i] = []
	if _escape != null and not plan.clue.is_empty() and plan.clue_room >= 0:
		var clue: Node3D = _build_clue(plan, level, faces, taken)
		if clue != null:
			root.add_child(clue)
	var plates: MeshInstance3D = _build_plates(plan, level, faces, taken)
	if plates != null:
		root.add_child(plates)
	if root.get_child_count() == 0:
		root.free()
		return null
	return root


## 可以貼東西的牆面：Vector3i(x, z, 方向)，表示 cell (x, z) 朝該方向的實牆。
## 通道房間內的牆留給通道模組。
static func wall_faces(plan: ChunkPlan) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	for z: int in MapGenerator.SIZE:
		for x: int in MapGenerator.SIZE:
			var room: int = plan.room_at(x, z)
			if room == plan.passage_room:
				continue
			for direction: int in 4:
				if plan.openings.has(Vector3i(x, z, direction)):
					continue
				var next: Vector2i = Vector2i(x, z) + MapGenerator.STEP[direction]
				var inside: bool = next.x >= 0 and next.y >= 0 and next.x < MapGenerator.SIZE and next.y < MapGenerator.SIZE
				if inside and plan.room_at(next.x, next.y) == room:
					continue
				result.append(Vector3i(x, z, direction))
	return result


## 牆面上的座標系：原點在該面中央高度 height 處，+X 為面對牆時的右方，+Z 朝房間內。
static func face_transform(face: Vector3i, cell_size: float, height: float) -> Transform3D:
	var toward: Vector2 = Vector2(MapGenerator.STEP[face.z])
	var normal: Vector3 = Vector3(-toward.x, 0, -toward.y)
	var center: Vector2 = (Vector2(face.x + 0.5, face.y + 0.5) + toward * (0.5 - WALL_HALF)) * cell_size
	var origin: Vector3 = Vector3(center.x, height, center.y) + normal * LIFT
	return Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), origin)


static func plate_text(value: int) -> String:
	return "%+03d" % value


static func _water_depth(plan: ChunkPlan, x: int, z: int) -> float:
	return float(plan.rooms[plan.room_at(x, z)].template.get("water", 0.0))


## 每個象限（8×8 cell）一塊門牌，內容都是本 chunk 的座標：左東西、右南北。
static func _build_plates(plan: ChunkPlan, level: Dictionary, faces: Array[Vector3i], taken: Array[Vector3i]) -> MeshInstance3D:
	var random: RandomNumberGenerator = MapRandom.rng([plan.rooms[0].seed, "plates", plan.coord.x, plan.coord.y])
	var picks: Array[Vector3i] = []
	var half: int = MapGenerator.SIZE >> 1
	for quarter: int in 4:
		var pool: Array[Vector3i] = []
		for face: Vector3i in faces:
			if int(face.x >= half) == quarter % 2 and int(face.y >= half) == quarter >> 1 and face not in taken:
				pool.append(face)
		if not pool.is_empty():
			picks.append(pool[random.randi_range(0, pool.size() - 1)])
	if picks.is_empty():
		return null
	var panel: SurfaceTool = SurfaceTool.new()
	panel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ink: SurfaceTool = SurfaceTool.new()
	ink.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell_size: float = level["cell_size"]
	for face: Vector3i in picks:
		var height: float = maxf(PLATE_HEIGHT, _water_depth(plan, face.x, face.y) + 0.5)
		add_plate(panel, ink, plate_text(plan.coord.x), plate_text(plan.coord.y), face_transform(face, cell_size, height))
	var mesh: ArrayMesh = panel.commit()
	ink.commit(mesh)
	mesh.surface_set_material(0, _material("plate", Color("#26221c")))
	mesh.surface_set_material(1, _material("plate_ink", Color("#bdb297"), 0.05))
	var result: MeshInstance3D = _instance("Plates", mesh)
	result.set_meta("faces", picks)
	result.set_meta("text", [plate_text(plan.coord.x), plate_text(plan.coord.y)])
	return result


static func add_plate(panel: SurfaceTool, ink: SurfaceTool, left: String, right: String, face: Transform3D) -> void:
	var gap: float = PLATE_DIGIT * 0.45
	var widest: float = maxf(Strokes.text_width(left, PLATE_DIGIT), Strokes.text_width(right, PLATE_DIGIT))
	var size: Vector2 = Vector2((gap + widest + PLATE_DIGIT * 0.4) * 2, PLATE_DIGIT * 1.8)
	var half: Vector2 = size / 2
	Strokes.add_quad(panel, [Vector2(-half.x, -half.y), Vector2(-half.x, half.y), Vector2(half.x, half.y), Vector2(half.x, -half.y)], face)
	var lines: Array[PackedVector2Array] = Strokes.text_lines(left, Vector2(-gap - Strokes.text_width(left, PLATE_DIGIT), -PLATE_DIGIT / 2), PLATE_DIGIT)
	lines.append_array(Strokes.text_lines(right, Vector2(gap, -PLATE_DIGIT / 2), PLATE_DIGIT))
	lines.append(PackedVector2Array([Vector2(0, -PLATE_DIGIT * 0.65), Vector2(0, PLATE_DIGIT * 0.65)]))
	lines.append(Strokes.box_line(Vector2.ZERO, size - Vector2(0.03, 0.03)))
	# 字疊在底板前方一點
	Strokes.add_lines(ink, lines, PLATE_DIGIT * 0.13, face.translated_local(Vector3(0, 0, 0.003)))


static func _build_clue(plan: ChunkPlan, level: Dictionary, faces: Array[Vector3i], taken: Array[Vector3i]) -> Node3D:
	var random: RandomNumberGenerator = MapRandom.rng([plan.rooms[plan.clue_room].seed, "clue"])
	if plan.clue == "world":
		return _build_token(plan, level, random)
	var face: Vector3i = _clue_face(plan, faces, random)
	if face.x < 0:
		return null
	var height: float = maxf(WRITING_HEIGHT, _water_depth(plan, face.x, face.y) + 0.7)
	var ink: SurfaceTool = SurfaceTool.new()
	ink.begin(Mesh.PRIMITIVE_TRIANGLES)
	var text: String = add_writing(ink, plan.clue, _escape, face_transform(face, level["cell_size"], height), random)
	var mesh: ArrayMesh = ink.commit()
	mesh.surface_set_material(0, _writing_material(level))
	var result: MeshInstance3D = _instance("Clue", mesh)
	result.set_meta("clue", plan.clue)
	result.set_meta("face", face)
	result.set_meta("text", text)
	taken.append(face)
	return result


## 線索房間的實牆中挑一面；房間四周全是開口時，改用離房間中心最近的牆。
static func _clue_face(plan: ChunkPlan, faces: Array[Vector3i], random: RandomNumberGenerator) -> Vector3i:
	var pool: Array[Vector3i] = []
	for face: Vector3i in faces:
		if plan.room_at(face.x, face.y) == plan.clue_room:
			pool.append(face)
	if not pool.is_empty():
		return pool[random.randi_range(0, pool.size() - 1)]
	var center: Vector2 = Rect2(plan.rooms[plan.clue_room].rect).get_center()
	var best: Vector3i = Vector3i(-1, -1, -1)
	var best_distance: float = INF
	for face: Vector3i in faces:
		var distance: float = center.distance_squared_to(Vector2(face.x + 0.5, face.y + 0.5))
		if distance < best_distance:
			best = face
			best_distance = distance
	return best


## 牆上的字或塗鴉。回傳代表內容的字串，供測試比對。
static func add_writing(ink: SurfaceTool, clue: String, escape: EscapePlan, face: Transform3D, random: RandomNumberGenerator) -> String:
	var lines: Array[PackedVector2Array] = []
	var content: String = ""
	if clue == "kind":
		lines = Strokes.doodle_lines(escape.kind, DOODLE_SIZE)
		content = escape.kind
	else:
		# 畫成一塊門牌的樣子，只寫得出其中一半。
		var left: bool = clue == "column"
		var text: String = plate_text(escape.chunk.x if left else escape.chunk.y)
		var gap: float = WRITING_DIGIT * 0.4
		var width: float = Strokes.text_width(text, WRITING_DIGIT)
		var x: float = -gap - width if left else gap
		lines = Strokes.text_lines(text, Vector2(x, -WRITING_DIGIT / 2), WRITING_DIGIT)
		var other: Vector2 = Vector2((gap + width / 2) * (1 if left else -1), 0)
		# 兩層相位相反的亂線，看起來是「塗掉」而不是另一個字。
		lines.append(Strokes.scribble_line(other, Vector2(width, WRITING_DIGIT * 0.9), random))
		lines.append(Strokes.scribble_line(other + Vector2(0.03, 0), Vector2(width, -WRITING_DIGIT * 0.8), random))
		lines.append(PackedVector2Array([Vector2(0, -WRITING_DIGIT * 0.75), Vector2(0, WRITING_DIGIT * 0.75)]))
		lines.append(Strokes.box_line(Vector2.ZERO, Vector2((gap + width + WRITING_DIGIT * 0.35) * 2, WRITING_DIGIT * 1.9)))
		content = text + "|" if left else "|" + text
	Strokes.add_lines(ink, lines, 0.028, face, random, 0.008)
	return content


## 出口世界的幾片地磚與一塊牆面碎片，用那個世界的材質。
static func _build_token(plan: ChunkPlan, level: Dictionary, random: RandomNumberGenerator) -> Node3D:
	var cell_size: float = level["cell_size"]
	var spot: Vector2 = _floor_spot(plan, level, random)
	var mesh: ArrayMesh = token_mesh(_exit_look(), random)
	var result: MeshInstance3D = _instance("Clue", mesh)
	result.position = Vector3(spot.x, _rest_height(plan, level, spot), spot.y)
	result.rotation.y = random.randf_range(0, TAU)
	result.set_meta("clue", "world")
	result.set_meta("text", _escape.level_id)
	return result


static func token_mesh(look: LevelLook, random: RandomNumberGenerator) -> ArrayMesh:
	var tile: BoxMesh = BoxMesh.new()
	tile.size = Vector3(0.28, 0.03, 0.28)
	var floor_tool: SurfaceTool = SurfaceTool.new()
	for offset: Vector2 in [Vector2(0, 0), Vector2(0.3, 0.02), Vector2(-0.01, 0.3), Vector2(0.33, 0.34), Vector2(-0.36, -0.12)]:
		var turn: Basis = Basis(Vector3.UP, random.randf_range(-0.2, 0.2))
		floor_tool.append_from(tile, 0, Transform3D(turn, Vector3(offset.x, 0.018, offset.y)))
	var shard: BoxMesh = BoxMesh.new()
	shard.size = Vector3(0.5, 0.36, 0.05)
	var wall_tool: SurfaceTool = SurfaceTool.new()
	var lean: Basis = Basis(Vector3.RIGHT, -0.5)
	wall_tool.append_from(shard, 0, Transform3D(lean, Vector3(0.05, 0.19, 0.05)))
	var mesh: ArrayMesh = floor_tool.commit()
	wall_tool.commit(mesh)
	mesh.surface_set_material(0, look.material("floor"))
	mesh.surface_set_material(1, look.material("wall"))
	return mesh


static func _exit_look() -> LevelLook:
	if not _looks.has(_escape.level_id):
		_looks[_escape.level_id] = LevelLook.create(LevelData.level(_escape.level_id))
	return _looks[_escape.level_id]


## 物品擺放的高度：地面；有水時浮在水面。
static func _rest_height(plan: ChunkPlan, level: Dictionary, spot: Vector2) -> float:
	var cell_size: float = level["cell_size"]
	var x: int = floori(spot.x / cell_size)
	var z: int = floori(spot.y / cell_size)
	for piece: Dictionary in RoomRelief.pieces(plan.rooms[plan.room_at(x, z)], level):
		if (piece["rect"] as Rect2).has_point(spot) and not str(piece["fill"]).is_empty():
			return RoomRelief.LIQUID_LEVEL[piece["fill"]]
	return RoomRelief.height_at(plan, level, spot) + _water_depth(plan, x, z)


static func _is_flat(plan: ChunkPlan, level: Dictionary, point: Vector2) -> bool:
	var height: float = RoomRelief.height_at(plan, level, point)
	for i: int in 8:
		if not is_equal_approx(RoomRelief.height_at(plan, level, point + Vector2.from_angle(i * PI / 4.0) * TOKEN_REACH), height):
			return false
	return true


## 線索房間裡沒有柱子、隔間、家具，且不跨在坡道或落差上的地面位置（公尺）。優先 cell 中央。
static func _floor_spot(plan: ChunkPlan, level: Dictionary, random: RandomNumberGenerator) -> Vector2:
	var cell_size: float = level["cell_size"]
	var room: ChunkPlan.PlacedRoom = plan.rooms[plan.clue_room]
	var blocked: Array[Rect2] = []
	for rect: Rect2 in RoomLayout.build(room):
		blocked.append(Rect2(rect.position * cell_size, rect.size * cell_size).grow(0.6))
	for offsets: Array in [[Vector2(0.5, 0.5)], [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]]:
		var pool: Array[Vector2] = []
		for z: int in range(room.rect.position.y, room.rect.end.y):
			for x: int in range(room.rect.position.x, room.rect.end.x):
				for offset: Vector2 in offsets:
					var point: Vector2 = (Vector2(x, z) + offset) * cell_size
					if not blocked.any(func(rect: Rect2) -> bool: return rect.has_point(point)) and _is_flat(plan, level, point):
						pool.append(point)
		if not pool.is_empty():
			return pool[random.randi_range(0, pool.size() - 1)]
	return Rect2(room.rect).get_center() * cell_size


## 亮牆用深色筆跡，暗牆用淺色。
static func _writing_material(level: Dictionary) -> StandardMaterial3D:
	var wall: Color = Color.from_string(str(level.get("theme", {}).get("wall", "")), Color.GRAY)
	if wall.get_luminance() > 0.45:
		return _material("writing_dark", Color("#2b1d15"))
	return _material("writing_light", Color("#d9d3c2"))


static func _material(key: String, color: Color, glow: float = 0.0) -> StandardMaterial3D:
	if not _materials.has(key):
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 1.0
		material.metallic_specular = 0.0
		if glow > 0.0:
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = glow
		_materials[key] = material
	return _materials[key]


static func _instance(node_name: String, mesh: ArrayMesh) -> MeshInstance3D:
	var result: MeshInstance3D = MeshInstance3D.new()
	result.name = node_name
	result.mesh = mesh
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return result
