class_name EscapePlan
extends RefCounted
## 由種子決定真正出口的位置，以及四條線索分散在哪些世界。

const KINDS: Array[String] = ["door", "stairs", "elevator", "wall", "hole"]
const CLUES: Array[String] = ["world", "column", "row", "kind"]
const MIN_DISTANCE: int = 32
const MAX_DISTANCE: int = 56

var level_id: String = ""
var chunk: Vector2i
var kind: String = ""
## 樓層 id -> 線索種類。同一個世界找到的線索永遠是同一條。
var clue_by_level: Dictionary = {}


static func create(world_seed: int, levels: Array) -> EscapePlan:
	var plan: EscapePlan = EscapePlan.new()
	var random: RandomNumberGenerator = MapRandom.rng([world_seed, "escape"])
	var ids: Array = []
	var candidates: Array = []
	for level: Dictionary in levels:
		ids.append(level["id"])
		if level.get("escape", false):
			candidates.append(level["id"])
	ids.sort()
	candidates.sort()
	plan.level_id = candidates[random.randi_range(0, candidates.size() - 1)]
	plan.chunk = Vector2i(_far(random), _far(random))
	plan.kind = KINDS[random.randi_range(0, KINDS.size() - 1)]
	# 線索不放在出口所在的世界，玩家必須先走訪其他地方。
	ids.erase(plan.level_id)
	var hosts: Array = MapRandom.shuffled(ids, random)
	for i: int in CLUES.size():
		plan.clue_by_level[hosts[i]] = CLUES[i]
	return plan


static func _far(random: RandomNumberGenerator) -> int:
	var value: int = random.randi_range(MIN_DISTANCE, MAX_DISTANCE)
	return value if random.randi_range(0, 1) == 0 else -value
