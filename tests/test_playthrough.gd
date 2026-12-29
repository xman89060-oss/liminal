extends RefCounted
## 從主選單玩到結局的完整流程：真的放進場景樹，按住前進鍵走進通道與出口。
## 中間的長途漫遊用傳送跳過。

const GAME: PackedScene = preload("res://src/game/game.tscn")
const SEED: int = 8
const TIMEOUT_MSEC: int = 30000
const WALK_FRAMES: int = 180
## 起步處離通道的距離：靠牆的通道最深 1.9 公尺，地洞只要站在洞外
const WALL_START: float = 2.4
const HOLE_START: float = 1.3

var _tree: SceneTree = Engine.get_main_loop()


## 只靠四條線索的內容，就能在出口周圍的通道裡認出唯一真正的那一條。
func test_four_clues_point_to_exactly_one_passage() -> String:
	for world_seed: int in 8:
		ClueBuilder.setup(world_seed)
		var escape: EscapePlan = LevelData.escape_plan(world_seed)
		var found: Dictionary = {}
		for id: String in escape.clue_by_level:
			var host: MapGenerator = LevelData.generator(world_seed, id)
			var node: Node3D = ClueBuilder.build(host.generate(host.clue_chunk_for(Vector2i.ZERO)), LevelData.level(id), null)
			var clue: Node = node.get_node("Clue")
			found[clue.get_meta("clue")] = clue.get_meta("text")
			node.free()
		if found.size() != EscapePlan.CLUES.size():
			return "種子 %d 只找到 %s" % [world_seed, found.keys()]
		var chunk: Vector2i = Vector2i(str(found["column"]).trim_suffix("|").to_int(), str(found["row"]).trim_prefix("|").to_int())
		var generator: MapGenerator = LevelData.generator(world_seed, found["world"])
		var matches: Array[String] = []
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var plan: ChunkPlan = generator.generate(chunk + Vector2i(dx, dz))
				if plan.passage_kind == found["kind"]:
					matches.append(plan.passage_to)
		if matches != ["ESCAPE"]:
			return "種子 %d 的線索 %s 指到 %s" % [world_seed, found, matches]
	return ""


func test_from_menu_to_ending_and_back() -> String:
	var original: String = SaveGame.path
	SaveGame.path = "user://test_playthrough_save.dat"
	DirAccess.remove_absolute(SaveGame.path)
	var game: Node = GAME.instantiate()
	_tree.root.add_child(game)
	var result: String = await _play(game)
	game.free()
	DirAccess.remove_absolute(SaveGame.path)
	SaveGame.path = original
	return result


## 五種外觀的真正出口都走得進去。
func test_every_kind_of_exit_can_be_walked_into() -> String:
	var original: String = SaveGame.path
	SaveGame.path = "user://test_playthrough_save.dat"
	var result: String = ""
	for kind: String in EscapePlan.KINDS:
		var world_seed: int = 1
		while LevelData.escape_plan(world_seed).kind != kind:
			world_seed += 1
		var world: GameWorld = GameWorld.new()
		_tree.root.add_child(world)
		world.start(world_seed)
		var escapes: Array[int] = []
		world.escaped.connect(func(value: int) -> void: escapes.append(value))
		if not await _walk_into_exit(world, world_seed, func() -> bool: return not escapes.is_empty()):
			result = "種子 %d 的 %s 出口走不進去" % [world_seed, kind]
		world.free()
		if not result.is_empty():
			break
	DirAccess.remove_absolute(SaveGame.path)
	SaveGame.path = original
	return result


func _play(game: Node) -> String:
	await _tree.process_frame
	if game.menu == null or game.menu.continue_button.visible:
		return "開始時應在主選單，且沒有 Continue"
	game.menu.start_requested.emit(SEED, false)
	if not await _until(func() -> bool: return game.world != null and not game.world.is_busy()):
		return "開局沒有載入完成"

	var from: Dictionary = DebugTeleport.to_passage(SEED, "L0", Vector2i.ZERO)
	var plan: ChunkPlan = LevelData.generator(SEED, "L0").generate(from["chunk"])
	var world: GameWorld = game.world
	if not await _walk_into(world, "L0", plan, func() -> bool: return world.is_busy()):
		return "走不進 %s 通道" % plan.passage_kind
	if not await _until(func() -> bool: return not world.is_busy()) or world.level_id != plan.passage_to:
		return "走進通道後應抵達 %s，實際在 %s" % [plan.passage_to, world.level_id]

	if not await _walk_into_exit(world, SEED, func() -> bool: return game.ending != null):
		return "走進真正的出口沒有看到結局"
	if game.world != null or not SaveGame.read().is_empty():
		return "結局時應卸載世界並清掉存檔"

	game.ending.advance(EndingScreen.BUTTONS_AT + EndingScreen.BUTTONS_FADE_SECONDS)
	game.ending.restart_button.pressed.emit()
	if not await _until(func() -> bool: return game.world != null and not game.world.is_busy()):
		return "結局後重新開始沒有載入完成"
	var next_seed: int = game.world.world_seed
	if game.ending != null or game.world.level_id != "L0" or SaveGame.read().get("world_seed") != next_seed:
		return "重新開始應在起點世界，並存下新種子"

	game.world.pause_menu.quit()
	await _tree.process_frame
	if game.menu == null or not game.menu.continue_button.visible:
		return "回主選單後應可 Continue"
	game.menu.continue_button.pressed.emit()
	if not await _until(func() -> bool: return game.world != null and not game.world.is_busy()) or game.world.world_seed != next_seed:
		return "Continue 沒有回到同一局"
	return ""


func _walk_into_exit(world: GameWorld, world_seed: int, done: Callable) -> bool:
	var escape: EscapePlan = LevelData.escape_plan(world_seed)
	var plan: ChunkPlan = LevelData.generator(world_seed, escape.level_id).generate(escape.chunk)
	return await _walk_into(world, escape.level_id, plan, done)


## 傳送到通道正前方、面向它，按住前進直到 done 回傳 true。
func _walk_into(world: GameWorld, level_id: String, plan: ChunkPlan, done: Callable) -> bool:
	if not await _until(func() -> bool: return not world.is_busy()):
		return false
	var level: Dictionary = LevelData.level(level_id)
	var cell: float = level["cell_size"]
	var placement: Transform3D = PassagePlacement.find(plan, level)
	var front: Vector3 = placement.basis.z
	var distance: float = WALL_START
	if plan.passage_kind == "hole":
		# 地洞沒有正面，從房間中央那一側走過去
		var middle: Vector2 = Rect2(plan.rooms[plan.passage_room].rect).get_center() * cell
		var toward: Vector3 = Vector3(middle.x, 0, middle.y) - placement.origin
		front = toward.normalized() if toward.length() > 0.1 else Vector3.RIGHT
		distance = HOLE_START
	var origin: Vector3 = Vector3(plan.coord.x, 0, plan.coord.y) * MapGenerator.SIZE * cell
	var start: Vector3 = origin + placement.origin + front * distance
	world.travel(level_id, plan.coord, {"position": start, "yaw": atan2(front.x, front.z)})
	if not await _until(func() -> bool: return not world.is_busy()):
		return false
	Input.action_press("move_forward")
	for frame: int in WALK_FRAMES:
		await _tree.physics_frame
		if done.call():
			break
	Input.action_release("move_forward")
	return done.call()


func _until(done: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIMEOUT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await _tree.process_frame
	return true
