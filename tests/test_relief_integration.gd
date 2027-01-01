extends RefCounted
## 高低差接上遊戲流程（M6-X1）：落點、讀檔、除錯傳送、出口世界的小物，以及 L0 的房間。

const SIZE: int = MapGenerator.SIZE
const SEEDS: Array[int] = [1, 2, 7, 12345]

const PIT: Dictionary = {"type": "pit", "rect": [2, 2, 3, 3], "depth": 1.0, "ramps": ["S"]}
const DAIS: Dictionary = {"type": "platform", "rect": [3, 3, 2, 2], "height": 0.9, "ramps": ["N", "E"]}
const NOOK: Dictionary = {"type": "pit", "rect": [0.25, 0.25, 1.5, 1.5], "depth": 0.7, "ramps": ["S"]}


func _level() -> Dictionary:
	return LevelData.level("L0")


## 西北角一間 cells × cells 的房間放高低差，其餘是一整片平地房間。
func _plan(features: Array, cells: int = 8) -> ChunkPlan:
	var plan: ChunkPlan = ChunkPlan.new()
	plan.cells.resize(SIZE * SIZE)
	plan.cells.fill(1)
	for i: int in 2:
		var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
		var side: int = cells if i == 0 else SIZE
		room.rect = Rect2i(0, 0, side, side)
		room.template = {"footprint": [side, side]}
		if i == 0:
			room.template["relief"] = features
		plan.rooms.append(room)
	for z: int in cells:
		for x: int in cells:
			plan.cells[z * SIZE + x] = 0
	return plan


func _restored(space: ChunkSpace, feet: Vector3) -> bool:
	return GameWorld.start_pose(space, {"position": feet, "yaw": 1.0})["position"] == feet


func _local(plan: ChunkPlan, level: Dictionary, position: Vector3) -> Vector2:
	var size: float = SIZE * float(level["cell_size"])
	return Vector2(position.x - plan.coord.x * size, position.z - plan.coord.y * size)


func test_l0_generates_pits_and_platforms() -> String:
	var level: Dictionary = _level()
	var kinds: Dictionary = {}
	var with_relief: int = 0
	var chunks: int = 0
	for world_seed: int in SEEDS:
		var generator: MapGenerator = LevelData.generator(world_seed, "L0")
		for z: int in range(-1, 2):
			for x: int in range(-1, 2):
				chunks += 1
				var found: bool = false
				for room: ChunkPlan.PlacedRoom in generator.generate(Vector2i(x, z)).rooms:
					for feature: Dictionary in room.template.get("relief", []):
						kinds[feature["type"]] = true
						found = true
				with_relief += int(found)
	if not kinds.has("pit") or not kinds.has("platform"):
		return "黃廳應同時有下沉區與高台：%s" % [kinds.keys()]
	if with_relief * 4 < chunks * 3:
		return "大部分 chunk 應看得到高低差：%d / %d" % [with_relief, chunks]
	return ""


func test_relief_chunks_stay_within_budget() -> String:
	var level: Dictionary = _level()
	var look: LevelLook = LevelLook.create(level)
	var generator: MapGenerator = LevelData.generator(7, "L0")
	for x: int in 6:
		var plan: ChunkPlan = generator.generate(Vector2i(x, 0))
		var root: Node3D = RoomBuilder.build(plan, level, look)
		var surfaces: int = 0
		var triangles: int = 0
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for i: int in mesh.get_surface_count():
				surfaces += 1
				triangles += (mesh as ArrayMesh).surface_get_array_len(i) / 3 if (mesh as ArrayMesh).surface_get_array_index_len(i) == 0 else (mesh as ArrayMesh).surface_get_array_index_len(i) / 3
		root.free()
		if surfaces > 40 or triangles > 30000:
			return "chunk %s 超出預算：draw call %d、三角形 %d" % [plan.coord, surfaces, triangles]
	return ""


func test_spawn_is_on_the_level_floor() -> String:
	var level: Dictionary = _level()
	for world_seed: int in SEEDS:
		var generator: MapGenerator = LevelData.generator(world_seed, "L0")
		for coord: Vector2i in [Vector2i.ZERO, Vector2i(-3, 5), Vector2i(9, -2)]:
			var plan: ChunkPlan = generator.generate(coord)
			var spawn: Vector3 = ChunkSpace.new(plan, level).spawn_position()
			var at: Vector2 = _local(plan, level, spawn)
			for i: int in 8:
				if spawn.y != 0.0 or RoomRelief.height_at(plan, level, at + Vector2.from_angle(i * PI / 4.0) * ChunkSpace.PLAYER_RADIUS) != 0.0:
					return "種子 %d chunk %s 的落點不在層地板：%s" % [world_seed, coord, spawn]
	# 起點正好在坑裡時要挪開
	var space: ChunkSpace = ChunkSpace.new(_plan([{"type": "pit", "rect": [6, 6, 4, 4], "depth": 1.0, "ramps": ["S"]}], SIZE), level)
	var moved: Vector3 = space.spawn_position()
	if moved.y != 0.0 or Rect2(24, 24, 16, 16).has_point(Vector2(moved.x, moved.z)):
		return "落點不應在坑裡：%s" % moved
	return ""


func test_saved_position_on_relief_is_restored() -> String:
	var level: Dictionary = _level()
	# 坑在 x 8～20、z 8～20，坡道在南側 z 17.5～20
	var plan: ChunkPlan = _plan([PIT])
	var space: ChunkSpace = ChunkSpace.new(plan, level)
	var ramp: float = RoomRelief.height_at(plan, level, Vector2(14, 18.75))
	var good: Array[Vector3] = [
		Vector3(14, -1.0, 12),
		Vector3(14, ramp + 0.02, 18.75),
		# 貼著坑壁
		Vector3(8.3, -1.0, 12),
		# 停在坑緣，中心已超出去，膠囊掛在邊上
		Vector3(8.1, -0.02, 12),
		Vector3(8.29, -0.22, 12),
		# 存檔時正從坑緣落下
		Vector3(9, -0.4, 12),
	]
	for feet: Vector3 in good:
		if not _restored(space, feet):
			return "坑裡的存檔位置沒有讀回：%s" % feet
	var bad: Array[Vector3] = [Vector3(4, -1.0, 4), Vector3(7.9, -1.0, 12), Vector3(14, -3, 12), Vector3(14, 1.5, 12)]
	for feet: Vector3 in bad:
		if _restored(space, feet):
			return "地面以下或半空中的位置應回落點：%s" % feet

	# 高台在 x 12～20、z 12～20，坡道在北側與東側
	space = ChunkSpace.new(_plan([DAIS]), level)
	for feet: Vector3 in [Vector3(16, 0.9, 16), Vector3(11.9, 0.88, 16), Vector3(11.7, 0.0, 16)]:
		if not _restored(space, feet):
			return "高台上與台邊的存檔位置沒有讀回：%s" % feet
	# 地圖改版前存在平地上的位置，現在落在高台裡面
	for feet: Vector3 in [Vector3(16, 0, 16), Vector3(12.2, 0, 16)]:
		if _restored(space, feet):
			return "陷在高台裡的位置應回落點：%s" % feet
	return ""


func test_debug_teleport_lands_on_the_ground() -> String:
	var level: Dictionary = _level()
	var off_level: int = 0
	var generator: MapGenerator = LevelData.generator(7, "L0")
	for x: int in 40:
		var target: Dictionary = DebugTeleport.to_chunk(7, "L0", Vector2i(x, 3))
		var plan: ChunkPlan = generator.generate(target["chunk"])
		var position: Vector3 = target["position"]
		var at: Vector2 = _local(plan, level, position)
		var ground: float = RoomRelief.height_at(plan, level, at)
		if not is_equal_approx(position.y, ground + DebugTeleport.LIFT):
			return "傳送高度 %.2f 和地面 %.2f 不符" % [position.y, ground]
		if not ChunkSpace.new(plan, level).is_clear(position, ChunkSpace.PLAYER_RADIUS):
			return "傳送落點站不住：%s" % position
		off_level += int(ground != 0.0)
	return "" if off_level > 0 else "40 個 chunk 都沒有落在下沉區或高台上，沒測到高度"


func test_clue_token_rests_on_flat_ground_or_liquid() -> String:
	var level: Dictionary = _level()
	ClueBuilder.setup(7)
	for fill: String in ["", "water"]:
		var nook: Dictionary = NOOK.duplicate()
		if not fill.is_empty():
			nook["fill"] = fill
		for room_seed: int in 8:
			var plan: ChunkPlan = _plan([nook], 2)
			plan.clue = "world"
			plan.clue_room = 0
			plan.rooms[0].seed = room_seed
			var root: Node3D = ClueBuilder.build(plan, level, null)
			var spot: Vector3 = (root.get_node("Clue") as Node3D).position
			root.free()
			var at: Vector2 = Vector2(spot.x, spot.z)
			# 2×2 房間的四個 cell 中心有兩個在坡道上，只能放在北側的坑底
			if not is_equal_approx(RoomRelief.height_at(plan, level, at), -0.7):
				return "物品應放在坑底平面：%s" % spot
			var expected: float = -0.7 if fill.is_empty() else -0.12
			if not is_equal_approx(spot.y, expected):
				return "物品高度 %.2f 應為 %.2f" % [spot.y, expected]
	return ""


## 在真的生成出來的下沉區裡存檔，讀回後站得住、不會掉穿或彈出去。
func test_game_resumes_at_the_bottom_of_a_pit() -> String:
	var level: Dictionary = _level()
	var spot: Vector3 = _pit_floor(5)
	if spot == Vector3.INF:
		return "找不到下沉區"
	var original: String = SaveGame.path
	SaveGame.path = "user://test_relief_save.dat"
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var world: GameWorld = GameWorld.new()
	tree.root.add_child(world)
	world.start(5, {"level_id": "L0", "players": {1: {"position": spot, "yaw": 0.0}}})
	var player: Player = world.players[1]
	var result: String = ""
	if not player.position.is_equal_approx(spot):
		result = "沒有回到坑底的存檔位置：%s，應為 %s" % [player.position, spot]
	for i: int in 2000:
		if not world.is_busy():
			break
		world.advance(0.05)
	for i: int in 30:
		await tree.physics_frame
	if result.is_empty() and (not player.is_on_floor() or player.position.distance_to(spot) > 0.1):
		result = "讀檔後位置跑掉：%s，應為 %s" % [player.position, spot]
	tree.root.remove_child(world)
	world.free()
	DirAccess.remove_absolute(SaveGame.path)
	SaveGame.path = original
	return result


## 起點附近第一個站得下的坑底中央（樓層座標）。
func _pit_floor(world_seed: int) -> Vector3:
	var level: Dictionary = _level()
	var generator: MapGenerator = LevelData.generator(world_seed, "L0")
	for x: int in 20:
		var plan: ChunkPlan = generator.generate(Vector2i(x, 0))
		var space: ChunkSpace = ChunkSpace.new(plan, level)
		for room: ChunkPlan.PlacedRoom in plan.rooms:
			for piece: Dictionary in RoomRelief.pieces(room, level):
				if piece["from"] != piece["to"] or piece["to"] >= 0.0:
					continue
				var middle: Vector2 = (piece["rect"] as Rect2).get_center()
				var feet: Vector3 = space.origin + Vector3(middle.x, piece["to"], middle.y)
				if space.is_clear(feet, ChunkSpace.PLAYER_RADIUS):
					return feet
	return Vector3.INF
