extends RefCounted
## 整合層的純邏輯：出生點、邊界外牆、讀檔位置。

const SEEDS: Array[int] = [1, 2, 7, 12345, 999999999]


func _plan(world_seed: int) -> ChunkPlan:
	return LevelData.generator(world_seed, "L0").generate(Vector2i.ZERO)


func _space(world_seed: int) -> ChunkSpace:
	return ChunkSpace.new(_plan(world_seed), LevelData.level("L0"))


func test_spawn_is_clear_and_deterministic() -> String:
	for world_seed: int in SEEDS:
		var space: ChunkSpace = _space(world_seed)
		var spawn: Vector3 = space.spawn_position()
		if not space.is_clear(spawn, ChunkSpace.PLAYER_RADIUS):
			return "種子 %d 的出生點卡在牆裡：%s" % [world_seed, spawn]
		if _space(world_seed).spawn_position() != spawn:
			return "種子 %d 的出生點不固定" % world_seed
		var ahead: Vector3 = spawn + Vector3.FORWARD.rotated(Vector3.UP, space.open_yaw(spawn))
		if not space.is_clear(ahead, ChunkSpace.PLAYER_RADIUS):
			return "種子 %d 出生時面向牆壁" % world_seed
	return ""


func test_seal_covers_every_border_opening() -> String:
	var plan: ChunkPlan = _plan(1)
	var level: Dictionary = LevelData.level("L0")
	var seals: Array[AABB] = ChunkSpace.new(plan, level).seal_boxes()
	var cell: float = level["cell_size"]
	var found: int = 0
	for key: Vector3i in plan.openings:
		var next: Vector2i = Vector2i(key.x, key.y) + MapGenerator.STEP[key.z]
		if Rect2i(0, 0, MapGenerator.SIZE, MapGenerator.SIZE).has_point(next):
			continue
		found += 1
		# 開口外側一點點、眼睛高度的位置必須在外牆裡
		var step: Vector2 = Vector2(MapGenerator.STEP[key.z])
		var mid: Vector2 = (Vector2(key.x, key.y) + Vector2(0.5, 0.5) + step * 0.5) * cell + step * 0.05
		var probe: Vector3 = Vector3(mid.x, 1.65, mid.y)
		if not seals.any(func(bounds: AABB) -> bool: return bounds.has_point(probe)):
			return "邊界開口 %s 沒有封住" % key
	return "" if found > 0 else "這個種子沒有邊界開口，測試無效"


func test_saved_position_is_restored_only_if_standable() -> String:
	var space: ChunkSpace = _space(1)
	var spawn: Vector3 = space.spawn_position()
	var moved: Vector3 = spawn + Vector3(0.2, 0, 0.1)
	var pose: Dictionary = GameWorld.start_pose(space, {"players": {1: {"position": moved, "yaw": 1.25}}}, 1)
	if pose["position"] != moved or pose["yaw"] != 1.25:
		return "沒有回到存檔位置：%s" % pose
	for bad: Vector3 in [Vector3(-5, 0, 5), Vector3(5, -20, 5), Vector3(0.05, 0, 0.05)]:
		pose = GameWorld.start_pose(space, {"players": {1: {"position": bad}}}, 1)
		if pose["position"] != spawn:
			return "無法站立的存檔位置應回出生點：%s" % bad
	if GameWorld.start_pose(space, {}, 1)["position"] != spawn:
		return "新局應在出生點"
	return ""
