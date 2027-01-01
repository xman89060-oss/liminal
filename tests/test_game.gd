extends RefCounted
## 整合層：出生點、讀檔位置、通道切換世界、逃脫。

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


func test_spawn_works_in_any_chunk_and_avoids_passage_room() -> String:
	for level_id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(level_id)
		var generator: MapGenerator = LevelData.generator(7, level_id)
		var plan: ChunkPlan = generator.generate(generator.passage_chunk_for(Vector2i(-9, 4)))
		var space: ChunkSpace = ChunkSpace.new(plan, level)
		var spawn: Vector3 = space.spawn_position()
		if not space.is_clear(spawn, ChunkSpace.PLAYER_RADIUS):
			return "%s 的落點卡在牆或家具裡：%s" % [level_id, spawn]
		if ChunkSpace.chunk_at(spawn, level) != plan.coord:
			return "%s 的落點不在指定的 chunk" % level_id
		var cell: Vector3 = (spawn - space.origin) / float(level["cell_size"])
		if plan.rooms[plan.passage_room].rect.has_point(Vector2i(floori(cell.x), floori(cell.z))):
			return "%s 的落點在通道房間裡" % level_id
	return ""


func test_saved_position_is_restored_only_if_standable() -> String:
	var level: Dictionary = LevelData.level("L0")
	for coord: Vector2i in [Vector2i.ZERO, Vector2i(-3, 5)]:
		var plan: ChunkPlan = LevelData.generator(1, "L0").generate(coord)
		var space: ChunkSpace = ChunkSpace.new(plan, level)
		var spawn: Vector3 = space.spawn_position()
		# 取一面落地牆的中心：chunk 角落不一定有牆
		var wall: AABB = WallBoxes.walls(plan, level).filter(func(box: WallBoxes.Box) -> bool: return box.aabb.position.y <= 0.0)[0].aabb
		var in_wall: Vector3 = space.origin + Vector3(wall.get_center().x, 0, wall.get_center().z)
		var moved: Vector3 = spawn + Vector3(0.2, 0, 0.1)
		var pose: Dictionary = GameWorld.start_pose(space, {"position": moved, "yaw": 1.25})
		if pose["position"] != moved or pose["yaw"] != 1.25:
			return "chunk %s 沒有回到存檔位置：%s" % [coord, pose]
		for bad: Vector3 in [space.origin + Vector3(-5, 0, 5), space.origin + Vector3(5, -20, 5), in_wall]:
			if GameWorld.start_pose(space, {"position": bad})["position"] != spawn:
				return "無法站立的存檔位置應回落點：%s" % bad
		if GameWorld.start_pose(space, {})["position"] != spawn:
			return "沒有存檔位置時應在落點"
	return ""


## 階梯平台比地面高，站在上面存的檔要原地讀回；其他懸空或陷在固定物裡的位置仍退回落點。
func test_saved_position_on_a_fixture_is_restored() -> String:
	var level: Dictionary = LevelData.level("L3")
	var generator: MapGenerator = LevelData.generator(1, "L3")
	for x: int in 400:
		var plan: ChunkPlan = generator.generate(Vector2i(x, 0))
		for room: ChunkPlan.PlacedRoom in plan.rooms:
			if str(room.template.get("params", {}).get("fixture", "")) != "steps":
				continue
			var space: ChunkSpace = ChunkSpace.new(plan, level)
			var middle: Vector2 = Rect2(room.rect).get_center() * float(level["cell_size"])
			var top: float = 0.0
			for box: WallBoxes.Box in WallBoxes.obstacles(plan, level):
				if Rect2(box.aabb.position.x, box.aabb.position.z, box.aabb.size.x, box.aabb.size.z).has_point(middle):
					top = box.aabb.end.y
			var deck: Vector3 = space.origin + Vector3(middle.x, top, middle.y)
			if top <= 0.5 or GameWorld.start_pose(space, {"position": deck, "yaw": 1.0})["position"] != deck:
				return "平台上的存檔位置沒有讀回：%s" % deck
			for bad: Vector3 in [deck + Vector3(0, 1.0, 0), Vector3(deck.x, 0, deck.z)]:
				if GameWorld.start_pose(space, {"position": bad})["position"] == bad:
					return "懸空或陷在平台裡的位置應回落點：%s" % bad
			return ""
	return "找不到有階梯的 chunk"


## 不放進場景樹，手動推進影格走完整個流程：開局、傳送到通道旁、走進通道、讀檔、逃脫。
func test_passage_switches_world_and_save_resumes_there() -> String:
	var original: String = SaveGame.path
	SaveGame.path = "user://test_game_save.dat"
	var world: GameWorld = GameWorld.new()
	world.start(5)
	var result: String = _journey(world)
	world.free()
	DirAccess.remove_absolute(SaveGame.path)
	SaveGame.path = original
	return result


func _journey(world: GameWorld) -> String:
	if not _settle(world) or world.level_id != "L0":
		return "開局沒有載入完成"
	var player: Player = world.players[1]
	if ChunkSpace.chunk_at(player.position, LevelData.level("L0")) != Vector2i.ZERO or not world.streamer.is_ready_at(player.position):
		return "開局應站在已建好的起點 chunk"

	var target: Dictionary = DebugTeleport.to_passage(5, "L0", Vector2i.ZERO)
	world.debug_panel.teleport_requested.emit(1, "L0", target["position"], target["yaw"])
	if not _settle(world) or not player.position.is_equal_approx(target["position"]):
		return "傳送到通道旁失敗：%s" % player.position
	var trigger: PassageTrigger = null
	for node: Node in world.streamer.find_children("*", "Area3D", true, false):
		if node is PassageTrigger and (node as PassageTrigger).plan.coord == target["chunk"]:
			trigger = node
	if trigger == null or not trigger.entered.is_connected(world._on_passage):
		return "通道的觸發區沒有接上"

	var plan: ChunkPlan = trigger.plan
	trigger.entered.emit(2, plan)
	if world.is_busy():
		return "別的玩家走進通道不應切換本機的世界"
	trigger.entered.emit(1, plan)
	if not world.is_busy():
		return "走進通道沒有開始切換"
	world.save_game()
	if SaveGame.read()["level_id"] != "L0":
		return "離開途中不應存下目的地或觸發區內的位置"
	if not _settle(world):
		return "切換世界沒有載入完成"
	var level: Dictionary = LevelData.level(plan.passage_to)
	var arrival: Vector2i = LevelData.generator(5, "L0").arrival_chunk(plan.coord, plan.passage_to)
	if world.level_id != plan.passage_to or ChunkSpace.chunk_at(player.position, level) != arrival:
		return "應抵達 %s 的 chunk %s，實際在 %s %s" % [plan.passage_to, arrival, world.level_id, player.position]
	if not world.streamer.is_ready_at(player.position):
		return "抵達後腳下的 chunk 沒有建好"
	var saved: Dictionary = SaveGame.read()
	if saved["level_id"] != plan.passage_to or saved["players"][1]["position"] != player.position:
		return "抵達後沒有存檔"

	var resumed: GameWorld = GameWorld.new()
	resumed.start(5, saved)
	var same: bool = _settle(resumed) and resumed.level_id == plan.passage_to and (resumed.players[1] as Player).position == player.position
	resumed.free()
	if not same:
		return "讀檔沒有回到原處"

	var escapes: Array[int] = []
	world.escaped.connect(func(world_seed: int) -> void: escapes.append(world_seed))
	plan.passage_to = "ESCAPE"
	world._on_passage(1, plan)
	for i: int in 20:
		world.advance(0.1)
	player.position.x += 1.0
	world.save_game()
	if escapes != [5] or SaveGame.read() != saved:
		return "逃脫應發出一次 escaped，之後不再存檔：%s" % [escapes]
	return ""


## 相機要看得到霧蓋滿處之外一點，又不能超過串流保證載入的範圍。
func test_camera_sees_no_further_than_what_is_loaded() -> String:
	for id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(id)
		var loaded: float = ChunkStreamer.LOAD_RADIUS * MapGenerator.SIZE * float(level["cell_size"])
		var reach: float = LevelLook.create(level).environment({"light": 1.0}).fog_depth_end
		var far: float = GameWorld.view_distance(level)
		if far <= reach or far >= loaded:
			return "%s 相機距離 %.1f 應介於霧 %.1f 與載入範圍 %.1f 之間" % [id, far, reach, loaded]
	return ""


## 走過區域交界時環境跟著位置漸變：chunk 中心是該區的樣子，相鄰位置之間沒有跳動。
func test_zone_environment_changes_gradually_with_position() -> String:
	var level: Dictionary = LevelData.level("L0")
	var generator: MapGenerator = LevelData.generator(5, "L0")
	var look: LevelLook = LevelLook.create(level)
	var size: float = MapGenerator.SIZE * float(level["cell_size"])
	var from: Vector2i = _zone_border(generator)
	var zones: ZoneEnvironment = ZoneEnvironment.new()
	var start: Vector3 = Vector3(from.x + 0.5, 0, from.y + 0.5) * size
	zones.enter(look, generator, size, start)
	var result: String = ""
	var here: float = look.environment(generator.zone_at(from)).ambient_light_energy
	var there: float = look.environment(generator.zone_at(from + Vector2i.RIGHT)).ambient_light_energy
	var previous: float = zones.environment.ambient_light_energy
	if not is_equal_approx(previous, here):
		result = "chunk 中心應完全是自己區域的亮度"
	for i: int in range(1, 101):
		zones.follow(start + Vector3(size * i / 100.0, 0, 0))
		var now: float = zones.environment.ambient_light_energy
		if absf(now - previous) > absf(there - here) / 100.0 + 0.001:
			result = "走 %d%% 時亮度突然跳動：%.3f -> %.3f" % [i, previous, now]
		previous = now
	if not is_equal_approx(previous, there):
		result = "走到隔壁中心應是隔壁區域的亮度"
	zones.free()
	return result


## 東西相鄰、亮度不同的第一對 chunk。
func _zone_border(generator: MapGenerator) -> Vector2i:
	for x: int in 200:
		var coord: Vector2i = Vector2i(x, 0)
		if generator.zone_at(coord)["light"] != generator.zone_at(coord + Vector2i.RIGHT)["light"]:
			return coord
	return Vector2i.ZERO


func _settle(world: GameWorld) -> bool:
	for i: int in 3000:
		world.advance(0.1)
		if not world.is_busy():
			return true
	return false
