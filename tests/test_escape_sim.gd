extends RefCounted

const Sim: GDScript = preload("res://tools/escape_sim.gd")
const World: GDScript = preload("res://tools/sim_world.gd")
const Walker: GDScript = preload("res://tools/sim_walker.gd")


func _walker(world_seed: int, id: String, chunk: Vector2i) -> Walker:
	var walker: Walker = Walker.new(true, MapRandom.rng([world_seed, "test"]))
	walker.arrive(World.new(world_seed, id), Sim.center_of(chunk))
	return walker


## 從出口世界最遠的抵達點，只靠門牌座標走得到真正出口，也不會一路走過頭。
## 種子 1008 曾讓模擬玩家越走越遠、永遠不回頭。
func test_exit_is_reachable_on_foot() -> String:
	for world_seed: int in [1, 1008]:
		var escape: EscapePlan = LevelData.escape_plan(world_seed)
		var far: Vector2i = -escape.chunk.sign() * MapGenerator.ARRIVAL_RANGE
		var walker: Walker = _walker(world_seed, escape.level_id, far)
		if not walker.navigate(escape.chunk):
			return "種子 %d 走不到出口 chunk %s" % [world_seed, escape.chunk]
		var direct: Vector2i = (escape.chunk - far).abs() * MapGenerator.SIZE
		if walker.steps > (direct.x + direct.y) * 12:
			return "種子 %d 繞了太遠（%d 步）" % [world_seed, walker.steps]
		var data: World.Chunk = walker.world.chunk(World.chunk_of(walker.at))
		if data.passage_to != "ESCAPE" or walker.world.flags(walker.at) & World.PASSAGE_FLAG == 0:
			return "種子 %d 停下的位置不是出口通道" % world_seed
	return ""


## 房內隔間牆要擋路，但整個 chunk 仍要走得通。
func test_inner_walls_block_moves_without_sealing_cells() -> String:
	var world: World = World.new(1, "L0")
	var blocked: int = 0
	for i: int in 6:
		var coord: Vector2i = Vector2i(i, 1)
		var walker: Walker = Walker.new(true, MapRandom.rng([1, "walls"]))
		walker.arrive(world, Sim.center_of(coord))
		var inside: Rect2i = Rect2i(coord * MapGenerator.SIZE, Vector2i.ONE * MapGenerator.SIZE)
		var reached: Dictionary = {walker.at: true}
		var queue: Array[Vector2i] = [walker.at]
		while not queue.is_empty():
			var cell: Vector2i = queue.pop_back()
			for direction: int in 4:
				var next: Vector2i = cell + MapGenerator.STEP[direction]
				if not inside.has_point(next):
					continue
				if not world.can_move(cell, direction):
					var data: World.Chunk = world.chunk(coord)
					blocked += int(data.room_of[World.index_of(cell)] == data.room_of[World.index_of(next)])
					continue
				if not reached.has(next):
					reached[next] = true
					queue.append(next)
		if reached.size() != MapGenerator.SIZE * MapGenerator.SIZE:
			return "chunk %s 只走得到 %d 格" % [coord, reached.size()]
	return "" if blocked > 0 else "沒有任何房內牆擋路"


## 每個有線索的世界，走得到並看得到線索。
func test_clues_can_be_found() -> String:
	var world_seed: int = 2
	var escape: EscapePlan = LevelData.escape_plan(world_seed)
	for id: String in escape.clue_by_level:
		var walker: Walker = _walker(world_seed, id, Vector2i.ZERO)
		# 上限只防無窮迴圈：模擬玩家常朝同一方向走很遠才折回
		walker.explore(func() -> bool: return walker.world.clue_seen or walker.entered.size() > 600)
		if not walker.world.clue_seen:
			return "%s 走過 %d 個 chunk 仍沒看到線索" % [id, walker.entered.size()]
	return ""


func test_same_seed_same_walk() -> String:
	var runs: Array[String] = []
	for i: int in 2:
		var walker: Walker = Walker.new(false, MapRandom.rng([3, "test"]))
		walker.arrive(World.new(3, "L0"), Sim.center_of(Vector2i.ZERO))
		var from: Variant = walker.leave()
		runs.append(str([from, walker.at, walker.steps, walker.seconds]))
	return "" if runs[0] == runs[1] else "兩次結果不同：%s %s" % runs


## 沒有線索時，一段路碰到出口的機率要極低（docs/design.md）。
func test_lucky_exit_is_very_unlikely() -> String:
	var bound: float = Sim.hit_bound(20.0)
	return "" if bound > 0.0 and bound < 1e-5 else "每段機率上限 %s" % String.num_scientific(bound)
