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


## 每個有線索的世界，走得到並看得到線索。
func test_clues_can_be_found() -> String:
	var world_seed: int = 2
	var escape: EscapePlan = LevelData.escape_plan(world_seed)
	for id: String in escape.clue_by_level:
		var walker: Walker = _walker(world_seed, id, Vector2i.ZERO)
		walker.explore(func() -> bool: return walker.world.clue_seen or walker.entered.size() > 120)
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
