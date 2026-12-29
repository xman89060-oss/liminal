extends RefCounted
## M4-B：在真正生成的地圖上模擬玩家找出口。
## 假設：以 cell 為單位四方向移動、步行速度、水中減速；看得到同一房間與直線 12 m 內的通道與線索；
## 不計停下來觀察、抄筆記、推理的時間，所以真人只會更久。

const World: GDScript = preload("res://tools/sim_world.gd")
const Walker: GDScript = preload("res://tools/sim_walker.gd")
const SIZE: int = MapGenerator.SIZE
## 一次造訪某個世界，走過這麼多 chunk 還沒看到線索就放棄
const GIVE_UP_CHUNKS: int = 36


static func center_of(coord: Vector2i) -> Vector2i:
	return coord * SIZE + Vector2i(SIZE / 2, SIZE / 2)


static func _world(worlds: Dictionary, world_seed: int, id: String) -> World:
	if not worlds.has(id):
		worlds[id] = World.new(world_seed, id)
	return worlds[id]


static func _start(walker: Walker, worlds: Dictionary, world_seed: int) -> void:
	walker.arrive(_world(worlds, world_seed, MapGenerator.START_LEVEL), center_of(Vector2i.ZERO))


## 穿過 from 的通道，抵達 to 世界。
static func _travel(walker: Walker, worlds: Dictionary, world_seed: int, from: Vector2i, to: String) -> void:
	var arrival: Vector2i = walker.world.generator.arrival_chunk(from, to)
	walker.arrive(_world(worlds, world_seed, to), center_of(arrival))


## 有線索的完整一局：找齊四條線索 → 回到出口世界 → 依門牌走到出口。
static func play(world_seed: int, careful: bool, give_up: int = GIVE_UP_CHUNKS) -> Dictionary:
	var escape: EscapePlan = LevelData.escape_plan(world_seed)
	var walker: Walker = Walker.new(careful, MapRandom.rng([world_seed, "sim", int(careful)]))
	var worlds: Dictionary = {}
	var id: String = MapGenerator.START_LEVEL
	_start(walker, worlds, world_seed)
	var clues: Dictionary = {}
	var clue_seconds: float = 0.0
	var passages: int = 0
	var result: Dictionary = {"done": false, "travel": 0.0, "final": 0.0}
	while walker.steps < Walker.STEP_LIMIT:
		var world: World = walker.world
		if clues.size() == EscapePlan.CLUES.size() and id == escape.level_id:
			var before: float = walker.seconds
			result["done"] = walker.navigate(escape.chunk)
			result["travel"] = before - clue_seconds
			result["final"] = walker.seconds - before
			break
		if clues.size() < EscapePlan.CLUES.size() and not clues.has(id):
			walker.explore(func() -> bool: return world.clue_seen or walker.entered.size() > give_up)
		var from: Variant = walker.leave()
		# 找路離開的途中看到的線索也算
		if world.clue_seen and not clues.has(id):
			clues[id] = true
			if clues.size() == EscapePlan.CLUES.size():
				clue_seconds = walker.seconds
		if from == null:
			break
		var to: String = world.chunk(from).passage_to
		passages += 1
		if to == "ESCAPE":
			result["done"] = true
			break
		id = to
		_travel(walker, worlds, world_seed, from, to)
	result.merge({"seconds": walker.seconds, "clues": clues.size(), "clue_seconds": clue_seconds, "passages": passages})
	return result


## 沒有線索、看到通道就走進去的玩家。回傳所有路段的統計。
static func wander(world_seed: int, segments: int) -> Dictionary:
	var walker: Walker = Walker.new(false, MapRandom.rng([world_seed, "wander"]))
	var worlds: Dictionary = {}
	var id: String = MapGenerator.START_LEVEL
	_start(walker, worlds, world_seed)
	var result: Dictionary = {"segments": 0, "in_escape_worlds": 0, "crossings": 0, "farthest": 0, "exits": 0}
	for i: int in segments:
		var world: World = walker.world
		var start: Vector2i = World.chunk_of(walker.at)
		var from: Variant = walker.leave()
		if from == null:
			break
		result["segments"] += 1
		result["crossings"] += walker.crossings
		if LevelData.level(id).get("escape", false):
			result["in_escape_worlds"] += 1
		for coord: Vector2i in walker.entered:
			var gap: Vector2i = (coord - start).abs()
			result["farthest"] = maxi(result["farthest"], maxi(gap.x, gap.y))
		var to: String = world.chunk(from).passage_to
		if to == "ESCAPE":
			result["exits"] += 1
			to = MapGenerator.START_LEVEL
		id = to
		_travel(walker, worlds, world_seed, from, to)
	result["seconds"] = walker.seconds
	return result


## 把一塊 side×side 個 chunk 的區域整個看過一遍，平均每個 chunk 要走幾秒。
static func sweep_seconds(world_seed: int, id: String, side: int) -> float:
	var walker: Walker = Walker.new(true, MapRandom.rng([world_seed, "sweep"]))
	var world: World = World.new(world_seed, id)
	walker.bounds = Rect2i(Vector2i.ZERO, Vector2i.ONE * side * SIZE)
	walker.arrive(world, center_of(Vector2i.ZERO))
	var left: Array[Vector2i] = []
	for z: int in side * SIZE:
		for x: int in side * SIZE:
			left.append(Vector2i(x, z))
	walker.explore(func() -> bool:
		while not left.is_empty() and world.is_seen(left.back()):
			left.pop_back()
		return left.is_empty())
	return walker.seconds / (side * side)


## 一段路（抵達到離開）踏進真正出口所在 chunk 的機率上限。
## crossings：平均每段跨越幾次 chunk 邊界。把玩家當成以 chunk 為格點的隨機漫步做精確遞推，
## 對所有可能的出口位置取平均；踏進次數不小於踏進機率，也沒扣掉周圍假出口，所以是上限。
static func hit_bound(crossings: float) -> float:
	const HALF: int = 72
	const WIDTH: int = HALF * 2 + 1
	var stay: float = crossings / (crossings + 1.0)
	var targets: PackedInt32Array = []
	for y: int in WIDTH:
		for x: int in WIDTH:
			var ax: int = absi(x - HALF)
			var ay: int = absi(y - HALF)
			if mini(ax, ay) >= EscapePlan.MIN_DISTANCE and maxi(ax, ay) <= EscapePlan.MAX_DISTANCE:
				targets.append(y * WIDTH + x)
	var mass: PackedFloat64Array = []
	mass.resize(WIDTH * WIDTH)
	var arrival: int = MapGenerator.ARRIVAL_RANGE
	var share: float = 1.0 / ((arrival * 2 + 1) * (arrival * 2 + 1))
	for y: int in range(HALF - arrival, HALF + arrival + 1):
		for x: int in range(HALF - arrival, HALF + arrival + 1):
			mass[y * WIDTH + x] = share
	var total: float = 0.0
	var alive: float = 1.0
	while alive > 1e-9:
		var next: PackedFloat64Array = []
		next.resize(WIDTH * WIDTH)
		for y: int in range(1, WIDTH - 1):
			for i: int in range(y * WIDTH + 1, y * WIDTH + WIDTH - 1):
				next[i] = (mass[i - 1] + mass[i + 1] + mass[i - WIDTH] + mass[i + WIDTH]) * stay * 0.25
		mass = next
		alive *= stay
		for i: int in targets:
			total += mass[i]
	return total / targets.size()
