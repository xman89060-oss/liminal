extends RefCounted

const LEVEL: Dictionary = {"cell_size": 4.0}
const PIT: Dictionary = {"type": "pit", "rect": [1, 1, 2, 3], "depth": 1.0, "ramps": ["S"], "fill": "water"}
const PLATFORM: Dictionary = {"type": "platform", "rect": [2, 2, 2, 1], "height": 0.8, "ramps": ["W", "E"], "run": 3.0}


func _room(features: Array, turn: int = 0, pos: Vector2i = Vector2i.ZERO) -> ChunkPlan.PlacedRoom:
	var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	room.template = {"footprint": [6.0, 5.0], "relief": features}
	room.rotation = turn
	room.rect = Rect2i(pos, Vector2i(6, 5) if turn % 2 == 0 else Vector2i(5, 6))
	return room


func _plan(room: ChunkPlan.PlacedRoom) -> ChunkPlan:
	var empty: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	empty.template = {"footprint": [1.0, 1.0]}
	var plan: ChunkPlan = ChunkPlan.new()
	plan.rooms = [empty, room]
	plan.cells.resize(MapGenerator.SIZE * MapGenerator.SIZE)
	plan.cells.fill(0)
	for z: int in range(room.rect.position.y, room.rect.end.y):
		for x: int in range(room.rect.position.x, room.rect.end.x):
			plan.cells[z * MapGenerator.SIZE + x] = 1
	return plan


func _check(actual: float, expected: float, what: String) -> String:
	return "" if is_equal_approx(actual, expected) else "%s：預期 %f，實際 %f" % [what, expected, actual]


func _first(failures: Array) -> String:
	for failure: String in failures:
		if not failure.is_empty():
			return failure
	return ""


func test_flat_room_has_no_pieces() -> String:
	var room: ChunkPlan.PlacedRoom = _room([])
	if not RoomRelief.pieces(room, LEVEL).is_empty():
		return "沒有 relief 不該有片段"
	return _check(RoomRelief.height_at(_plan(room), LEVEL, Vector2(10, 10)), 0.0, "平地")


func test_pit_ramp_is_inside_rect_and_default_run() -> String:
	var pieces: Array[Dictionary] = RoomRelief.pieces(_room([PIT]), LEVEL)
	if pieces.size() != 2:
		return "下沉區應有坡面與平底兩片，實際 %d" % pieces.size()
	var ramp: Dictionary = pieces[0]
	var flat: Dictionary = pieces[1]
	# rect = (4, 4, 8, 12) m；坡道水平長 = 1.0 × 2.5，貼南邊
	if ramp["rect"] != Rect2(4, 13.5, 8, 2.5) or flat["rect"] != Rect2(4, 4, 8, 9.5):
		return "範圍錯誤 %s %s" % [ramp["rect"], flat["rect"]]
	if ramp["dir"] != 2 or ramp["from"] != -1.0 or ramp["to"] != 0.0 or flat["from"] != -1.0 or flat["to"] != -1.0:
		return "坡向或高度錯誤 %s %s" % [ramp, flat]
	return "" if ramp["fill"] == "water" and flat["fill"] == "water" else "fill 要帶到每一片"


func test_pit_with_opposite_ramps_has_no_flat_when_they_meet() -> String:
	var pit: Dictionary = {"type": "pit", "rect": [1, 1, 2, 2], "depth": 1.0, "ramps": ["W", "E"], "run": 4.0}
	var pieces: Array[Dictionary] = RoomRelief.pieces(_room([pit]), LEVEL)
	return "" if pieces.size() == 2 else "兩坡會合時不該有平底，實際 %d 片" % pieces.size()


func test_platform_ramps_extend_outward() -> String:
	var plan: ChunkPlan = _plan(_room([PLATFORM]))
	# 台面 (8, 8, 8, 4) m，東西各伸出 3 m
	return _first([
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(12, 10)), 0.8, "台面"),
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(6.5, 10)), 0.4, "西坡中點"),
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(17.5, 10)), 0.4, "東坡中點"),
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(4.9, 10)), 0.0, "坡外"),
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(12, 7.5)), 0.0, "台側落差"),
	])


func test_height_at_in_pit_and_outside_chunk() -> String:
	var plan: ChunkPlan = _plan(_room([PIT]))
	return _first([
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(8, 6)), -1.0, "池底"),
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(8, 14.75)), -0.5, "坡道中點"),
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(8, 16.5)), 0.0, "池外"),
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(-1, 6)), 0.0, "chunk 外"),
		_check(RoomRelief.height_at(plan, LEVEL, Vector2(8, 70)), 0.0, "chunk 外"),
	])


## 旋轉方式要和 socket 一致：模板上的同一個 cell 轉完後高度不變。
func test_rotation_matches_socket_rotation() -> String:
	var flat: Array[Vector2] = [Vector2(2.0, 1.5), Vector2(2.3, 3.7), Vector2(0.6, 2.5), Vector2(4.2, 2.5), Vector2(2.9, 3.9)]
	var pit: Dictionary = {"type": "pit", "rect": [1, 2, 2, 2], "depth": 1.2, "ramps": ["W"]}
	var platform: Dictionary = {"type": "platform", "rect": [3.5, 1, 1, 2], "height": 0.5, "ramps": ["S"]}
	var pos: Vector2i = Vector2i(3, 2)
	var base: ChunkPlan = _plan(_room([pit, platform], 0, pos))
	for turn: int in range(1, 4):
		var turned: ChunkPlan = _plan(_room([pit, platform], turn, pos))
		for local: Vector2 in flat:
			var point: Vector2 = local
			var size: Vector2 = Vector2(6, 5)
			for i: int in turn:
				point = Vector2(size.y - point.y, point.x)
				size = Vector2(size.y, size.x)
			var expected: float = RoomRelief.height_at(base, LEVEL, (Vector2(pos) + local) * 4.0)
			var actual: float = RoomRelief.height_at(turned, LEVEL, (Vector2(pos) + point) * 4.0)
			if absf(expected - actual) > 0.001:
				return "轉 %d 次後 %s 高度 %f，原本 %f" % [turn, local, actual, expected]
	return ""
