extends RefCounted
## M6-E：多層串流。世界是 test_decks.gd 裡接上測試用連通件的 L0。

const Decks: GDScript = preload("res://tests/test_decks.gd")
const LOWER: int = ChunkPlan.PlacedRoom.LINK_LOWER
const UPPER: int = ChunkPlan.PlacedRoom.LINK_UPPER
## 足以把任何測試情境載完的影格數
const ENOUGH: int = 900
const PITCH: float = 4.8
const SIDE: float = 64.0

var _built: Array[Vector3i] = []


func _part(plan: ChunkPlan, _level: Dictionary, _look: Object) -> Node3D:
	_built.append(Vector3i(plan.coord.x, plan.deck, plan.coord.y))
	var node: Node3D = Node3D.new()
	var shell: Node3D = Node3D.new()
	shell.name = "DepthShell"
	node.add_child(shell)
	return node


func _streamer(changes: Dictionary = {}) -> ChunkStreamer:
	var fixture: RefCounted = Decks.new()
	var streamer: ChunkStreamer = ChunkStreamer.new()
	streamer.builders = [_part]
	streamer.look_factory = func(_unused: Dictionary) -> Object: return null
	streamer._start(fixture._level(changes), fixture._generator(changes))
	return streamer


func _run(streamer: ChunkStreamer, position: Vector3, steps: int = ENOUGH) -> void:
	streamer.set_viewers({1: position})
	for i: int in steps:
		streamer.step()


func _loaded(streamer: ChunkStreamer) -> Dictionary:
	var result: Dictionary = {}
	for child: Node in streamer.get_children():
		if not child.is_queued_for_deletion():
			var at: Vector3 = (child as Node3D).position
			result[Vector3i(roundi(at.x / SIDE), roundi(at.y / PITCH), roundi(at.z / SIDE))] = child
	return result


func _on_deck(streamer: ChunkStreamer, deck: int) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	for key: Vector3i in _loaded(streamer):
		if key.y == deck:
			result.append(key)
	return result


func _center(x: int, z: int, deck: int = 0) -> Vector3:
	return Vector3((x + 0.5) * SIDE, deck * PITCH, (z + 0.5) * SIDE)


## 找一個在指定端有指定種類連通件的房間，回傳房間中央的腳底位置。
func _find_link(changes: Dictionary, kind: String, side: int) -> Vector3:
	var generator: MapGenerator = Decks.new()._generator(changes)
	for i: int in 400:
		var coord: Vector2i = Vector2i(i % 20, i / 20)
		for room: ChunkPlan.PlacedRoom in generator.generate(coord, 0).rooms:
			if room.link_side == side and room.template["link"] == kind:
				var center: Vector2 = Vector2(coord) * SIDE + Rect2(room.rect).get_center() * 4.0
				return Vector3(center.x, 0, center.y)
	return Vector3.INF


func test_view_distance_matches_game_world() -> String:
	for id: String in LevelData.ids():
		var streamer: ChunkStreamer = ChunkStreamer.new()
		streamer.builders = [_part]
		streamer.look_factory = func(_unused: Dictionary) -> Object: return null
		streamer.setup(1, id)
		var mine: float = streamer._view_distance
		streamer.free()
		if not is_equal_approx(mine, GameWorld.view_distance(LevelData.level(id))):
			return "%s 的視線距離與 GameWorld 不同" % id
	return ""


func test_chunks_sit_on_their_deck() -> String:
	var streamer: ChunkStreamer = _streamer({"link_rate": 1.0})
	var here: Vector3 = _center(0, 0, -1)
	_run(streamer, here)
	var own: Array[Vector3i] = _on_deck(streamer, -1)
	var problem: String = ""
	if own.size() != 9:
		problem = "所在層載入 %d 個" % own.size()
	for key: Vector3i in _loaded(streamer):
		var node: Node3D = _loaded(streamer)[key]
		if node.position != Vector3(key.x * SIDE, key.y * PITCH, key.z * SIDE):
			problem = "%s 位置錯誤" % key
	if not streamer.is_ready_at(here) or streamer.is_ready_at(_center(0, 0, 1)):
		problem = "is_ready_at 沒有依 y 判斷層"
	streamer.free()
	return problem


func test_neighbour_decks_load_only_nearby_openings() -> String:
	for changes: Dictionary in [{"link_rate": 1.0}, {"link_rate": 0.5}]:
		var streamer: ChunkStreamer = _streamer(changes)
		var generator: MapGenerator = Decks.new()._generator(changes)
		var here: Vector3 = _center(2, 3)
		_run(streamer, here)
		var problem: String = ""
		for deck: int in [-1, 1]:
			var found: Array[Vector3i] = _on_deck(streamer, deck)
			if found.size() > ChunkStreamer.OPENING_LIMIT:
				problem = "第 %d 層載入 %d 個" % [deck, found.size()]
			if changes["link_rate"] == 1.0 and found.is_empty():
				problem = "第 %d 層沒有載入任何開口" % deck
			for key: Vector3i in found:
				if generator.slab_links(Vector2i(key.x, key.z), mini(0, deck)).is_empty():
					problem = "%s 沒有開口卻載入了" % key
			var below: Vector3i = Vector3i(2, deck, 3)
			var openings: Array = streamer._openings_at(Vector2i(2, 3), mini(0, deck))
			var point: Vector2 = Vector2(here.x, here.z)
			for area: Rect2 in openings:
				if point.distance_to(point.clamp(area.position, area.end)) <= streamer._view_distance and not below in found:
					problem = "正上下方有開口卻沒載入：%s" % below
		streamer.free()
		if not problem.is_empty():
			return problem
	return ""


func test_standing_still_does_not_rebuild() -> String:
	var streamer: ChunkStreamer = _streamer({"link_rate": 1.0})
	_run(streamer, _center(0, 0))
	var count: int = _built.size()
	_run(streamer, _center(0, 0))
	streamer.free()
	return "" if _built.size() == count else "原地不動又多建了 %d 次" % (_built.size() - count)


func test_ramp_room_preloads_target_deck() -> String:
	var changes: Dictionary = {"link_rate": 1.0, "links": {"hole": 0, "ramp": 1, "stairs": 0}}
	for case: Array in [[LOWER, 1], [UPPER, -1]]:
		var here: Vector3 = _find_link(changes, "ramp", case[0])
		if here == Vector3.INF:
			return "找不到坡道"
		var streamer: ChunkStreamer = _streamer(changes)
		_built.clear()
		_run(streamer, here)
		var target: int = case[1]
		var column: Vector3i = streamer._key_at(here)
		var problem: String = ""
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				if not column + Vector3i(dx, target, dz) in _loaded(streamer):
					problem = "目標層 %d 少了 (%d, %d)" % [target, dx, dz]
		# 目標層排在本層之後；往下的開口例外，正下方那塊先蓋
		var own_done: int = 0
		var first_target: Vector3i = Vector3i.MAX
		for key: Vector3i in _built:
			if key.y == 0:
				own_done += 1
			elif key != column + Vector3i(0, -1, 0) and first_target == Vector3i.MAX:
				first_target = key
				if own_done < 9:
					problem = "本層只完成 %d 個就開始蓋 %s" % [own_done, key]
		if target < 0 and _built.find(column + Vector3i(0, -1, 0)) > _built.find(column):
			problem = "站在開口上方時，下面要比腳下那塊先完成"
		# 走到另一層時，腳下已經蓋好
		if not streamer.is_ready_at(here + Vector3(0, target * PITCH, 0)):
			problem = "換層時目標層還沒好"
		var count: int = _built.size()
		_run(streamer, here + Vector3(0, target * PITCH, 0), 60)
		_run(streamer, here, 60)
		if _built.slice(count).any(func(key: Vector3i) -> bool: return key.y == 0 or (key.y == target and maxi(absi(key.x - column.x), absi(key.z - column.z)) <= 1)):
			problem = "上下來回時重建了剛才的 chunk"
		streamer.free()
		if not problem.is_empty():
			return problem
	return ""


func test_hole_preloads_downwards_only() -> String:
	var changes: Dictionary = {"link_rate": 1.0, "links": {"hole": 1, "ramp": 0, "stairs": 0}}
	for case: Array in [[UPPER, [-1]], [LOWER, []]]:
		var here: Vector3 = _find_link(changes, "hole", case[0])
		if here == Vector3.INF:
			return "找不到地洞"
		var streamer: ChunkStreamer = _streamer(changes)
		_run(streamer, here)
		var targets: Array = streamer._target_decks(here, 0.0)
		streamer.free()
		if targets != case[1]:
			return "地洞 %s 端的目標層是 %s" % [case[0], targets]
	return ""


## 在房門口來回走，預載的目標層不能一直丟掉重建；走遠了才放掉，一次一個。
func test_target_deck_is_kept_near_the_room() -> String:
	var changes: Dictionary = {"link_rate": 1.0, "links": {"hole": 1, "ramp": 0, "stairs": 0}, "shaft_rate": 0.0}
	var inside: Vector3 = _find_link(changes, "hole", UPPER)
	if inside == Vector3.INF:
		return "找不到地洞"
	var streamer: ChunkStreamer = _streamer(changes)
	_run(streamer, inside)
	var column: Vector3i = streamer._key_at(inside)
	var room: Rect2 = Rect2()
	for link: ChunkPlan.PlacedRoom in streamer._chunks[column].links:
		var area: Rect2 = streamer._room_area(Vector2i(column.x, column.z), link.rect)
		if area.has_point(Vector2(inside.x, inside.z)):
			room = area
	var doorway: Vector3 = Vector3(room.position.x - 1.0, 0, room.get_center().y)
	var before: int = _on_deck(streamer, -1).size()
	_run(streamer, doorway, 60)
	var kept: int = _on_deck(streamer, -1).size()
	var count: int = _built.size()
	_run(streamer, inside, 60)
	var rebuilt: int = _built.size() - count
	streamer.set_viewers({1: inside + Vector3(SIDE * 5, 0, 0)})
	var previous: int = streamer.get_children().filter(func(node: Node) -> bool: return node.is_queued_for_deletion()).size()
	var too_fast: bool = false
	for i: int in ENOUGH:
		streamer.step()
		var now: int = streamer.get_children().filter(func(node: Node) -> bool: return node.is_queued_for_deletion()).size()
		too_fast = too_fast or now - previous > 1
		previous = now
	var leftover: bool = column in _loaded(streamer) or column + Vector3i(0, -1, 0) in _loaded(streamer)
	streamer.free()
	if before < 9 or kept < before or rebuilt != 0:
		return "房門口來回：原本 %d 個、剩 %d 個、重建 %d 次" % [before, kept, rebuilt]
	if too_fast or leftover:
		return "走遠後應逐一卸載乾淨"
	return ""


func test_depth_shell_only_on_viewer_deck() -> String:
	var streamer: ChunkStreamer = _streamer({"link_rate": 1.0})
	_run(streamer, _center(0, 0))
	var problem: String = _check_shells(streamer, [0])
	streamer.set_viewers({1: _center(0, 0, -1)})
	if problem.is_empty():
		problem = _check_shells(streamer, [-1])
	streamer.set_viewers({1: _center(0, 0, -1), 2: _center(0, 0, 1)})
	if problem.is_empty():
		problem = _check_shells(streamer, [-1, 1])
	streamer.free()
	return problem


func _check_shells(streamer: ChunkStreamer, visible_decks: Array) -> String:
	var loaded: Dictionary = _loaded(streamer)
	for key: Vector3i in loaded:
		for shell: Node in (loaded[key] as Node).find_children("DepthShell", "Node3D", true, false):
			if (shell as Node3D).visible != (key.y in visible_decks):
				return "看 %s 層時 %s 的 DepthShell 顯示錯誤" % [visible_decks, key]
	return ""
