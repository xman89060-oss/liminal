extends RefCounted
## 模擬玩家。careful：記得看過哪裡，直接走向最近的未知處；否則只憑印象挑走得少的方向。

const World: GDScript = preload("res://tools/sim_world.gd")
const SIZE: int = MapGenerator.SIZE
## 只走向這個範圍內（chunk）看過的通道，更遠的就另外找
const PASSAGE_REACH: int = 3
const STEP_LIMIT: int = 3_000_000
const BFS_LIMIT: int = 60_000
## 一般玩家認路時，不照最近方向走的機率
const CASUAL_NOISE: float = 0.3
## 認路時，腳下比最有希望的岔路還遠這麼多 cell 就折回去
const LEASH: int = 16

var careful: bool
var random: RandomNumberGenerator
var world: World
var at: Vector2i
var heading: int = 0
var seconds: float = 0.0
var steps: int = 0
## 目前這段路進過的 chunk
var entered: Dictionary = {}
var crossings: int = 0
## 非空時，careful 的探索只以這個範圍（cell）內的未知處為目標
var bounds: Rect2i = Rect2i()


func _init(is_careful: bool, source: RandomNumberGenerator) -> void:
	careful = is_careful
	random = source


func arrive(target: World, cell: Vector2i) -> void:
	world = target
	at = cell
	entered = {World.chunk_of(at): true}
	crossings = 0
	world.look(at)


func move(next: Vector2i) -> void:
	var coord: Vector2i = World.chunk_of(next)
	if coord != World.chunk_of(at):
		crossings += 1
	at = next
	steps += 1
	seconds += world.seconds(at)
	entered[coord] = true
	world.visit(at)
	world.look(at)


## 最短路徑（不含起點）；goal 為 func(cell) -> bool，找不到時回傳空陣列。
## known 非空時只走裡面的 cell（goal 本身除外）。
func path_to(goal: Callable, known: Dictionary = {}) -> Array[Vector2i]:
	var parent: Dictionary = {at: at}
	var queue: Array[Vector2i] = [at]
	var head: int = 0
	while head < queue.size() and queue.size() < BFS_LIMIT:
		var cell: Vector2i = queue[head]
		head += 1
		for direction: int in 4:
			if not world.can_move(cell, direction):
				continue
			var next: Vector2i = cell + MapGenerator.STEP[direction]
			if parent.has(next):
				continue
			parent[next] = cell
			if goal.call(next):
				var result: Array[Vector2i] = []
				while next != at:
					result.append(next)
					next = parent[next]
				result.reverse()
				return result
			if known.is_empty() or known.has(next):
				queue.append(next)
	return []


func walk_to(goal: Callable) -> bool:
	if goal.call(at):
		return true
	var path: Array[Vector2i] = path_to(goal)
	for cell: Vector2i in path:
		move(cell)
	return not path.is_empty()


## 到處走到 done 成立為止。超過步數上限或無處可去時回傳 false。
func explore(done: Callable) -> bool:
	while not done.call():
		if steps >= STEP_LIMIT:
			return false
		if not careful:
			_wander()
			continue
		var path: Array[Vector2i] = path_to(func(cell: Vector2i) -> bool:
			return not world.is_seen(cell) and (not bounds.has_area() or bounds.has_point(cell)))
		if path.is_empty():
			return false
		for cell: Vector2i in path:
			move(cell)
			if done.call():
				break
	return true


## 走向看過、沒走過且夠近的通道，沒有就先找一個。回傳通道所在的 chunk，失敗回傳 null。
func leave() -> Variant:
	var near: Callable = func() -> bool:
		var here: Vector2i = World.chunk_of(at)
		for coord: Vector2i in world.passages:
			var gap: Vector2i = (coord - here).abs()
			if not world.used.has(coord) and maxi(gap.x, gap.y) <= PASSAGE_REACH:
				return true
		return false
	if not explore(near):
		return null
	var goal: Callable = func(cell: Vector2i) -> bool:
		var coord: Vector2i = World.chunk_of(cell)
		return world.passages.has(coord) and not world.used.has(coord) and world.flags(cell) & World.PASSAGE_FLAG != 0
	if not walk_to(goal):
		return null
	var from: Vector2i = World.chunk_of(at)
	world.used[from] = true
	return from


## 依門牌走向目標 chunk 的通道：優先走更接近的方向，繞遠了就回頭試先前看到的岔路。
func navigate(target: Vector2i) -> bool:
	var aim: Vector2i = target * SIZE + Vector2i(SIZE / 2, SIZE / 2)
	var visited: Dictionary = {at: true}
	# 還沒走的岔路，依離目標的遠近分桶
	var forks: Dictionary = {}
	var nearest: int = 1 << 30
	while steps < STEP_LIMIT:
		if world.passages.has(target):
			return walk_to(func(cell: Vector2i) -> bool:
				return World.chunk_of(cell) == target and world.flags(cell) & World.PASSAGE_FLAG != 0)
		var options: Array[Vector2i] = []
		var closest: Vector2i = at
		var distance: int = 1 << 30
		for direction: int in 4:
			var next: Vector2i = at + MapGenerator.STEP[direction]
			if visited.has(next) or not world.can_move(at, direction):
				continue
			options.append(next)
			var d: int = _manhattan(next, aim)
			if not forks.has(d):
				forks[d] = []
			forks[d].append(next)
			nearest = mini(nearest, d)
			if d < distance:
				distance = d
				closest = next
		# 丟掉已經走過的岔路
		while not forks.is_empty():
			if not forks.has(nearest) or forks[nearest].is_empty():
				forks.erase(nearest)
				nearest += 1
			elif visited.has(forks[nearest].back()):
				forks[nearest].pop_back()
			else:
				break
		if forks.is_empty():
			return false
		if not options.is_empty() and distance <= nearest + LEASH:
			if not careful and random.randf() < CASUAL_NOISE:
				closest = options[random.randi_range(0, options.size() - 1)]
			visited[closest] = true
			move(closest)
		else:
			var fork: Vector2i = forks[nearest].pop_back()
			var path: Array[Vector2i] = path_to(func(cell: Vector2i) -> bool: return cell == fork, visited)
			if path.is_empty():
				continue
			for cell: Vector2i in path:
				move(cell)
			visited[fork] = true
	return false


static func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _wander() -> void:
	var best: Array[int] = []
	var fewest: int = 1 << 30
	for direction: int in 4:
		if not world.can_move(at, direction):
			continue
		var count: int = world.visit_count(at + MapGenerator.STEP[direction])
		if count < fewest:
			fewest = count
			best.clear()
		if count == fewest:
			best.append(direction)
	if heading not in best:
		heading = best[random.randi_range(0, best.size() - 1)]
	move(at + MapGenerator.STEP[heading])
