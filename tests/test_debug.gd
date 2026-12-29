extends RefCounted
## 除錯面板與傳送：節點不進場景樹，直接呼叫方法。

const SEED: int = 7


## 落點必須在該 chunk 內，且不碰到任何實際有碰撞的牆或家具。
func _problem(plan: ChunkPlan, level: Dictionary, position: Vector3) -> String:
	if DebugTeleport.chunk_of(position, level) != plan.coord:
		return "不在 chunk %s 內" % str(plan.coord)
	var local: Vector2 = Vector2(position.x, position.z) - Vector2(plan.coord * MapGenerator.SIZE) * float(level["cell_size"])
	var boxes: Array[AABB] = []
	for box: WallBoxes.Box in WallBoxes.walls(plan, level) + WallBoxes.obstacles(plan, level):
		boxes.append(box.aabb)
	boxes.append_array(PropBuilder.collect(plan, level).solids)
	for box: AABB in boxes:
		if box.position.y < 1.75 and box.end.y > 0.05 and Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(0.3).has_point(local):
			return "卡在牆或家具裡 %s" % str(position)
	return ""


func test_chunk_and_cell_of_negative_position() -> String:
	var level: Dictionary = {"cell_size": 4}
	var at: Vector3 = Vector3(-1.0, 0.0, 65.0)
	if DebugTeleport.chunk_of(at, level) != Vector2i(-1, 1) or DebugTeleport.cell_of(at, level) != Vector2i(15, 0):
		return "得到 %s %s" % [DebugTeleport.chunk_of(at, level), DebugTeleport.cell_of(at, level)]
	return ""


func test_landing_is_clear_in_every_world() -> String:
	for id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(id)
		for world_seed: int in [1, SEED]:
			var generator: MapGenerator = LevelData.generator(world_seed, id)
			var targets: Array[Dictionary] = [DebugTeleport.to_clue(world_seed, id, Vector2i.ZERO)]
			for coord: Vector2i in [Vector2i.ZERO, Vector2i(-3, 5), Vector2i(40, -41)]:
				targets.append(DebugTeleport.to_chunk(world_seed, id, coord))
			for target: Dictionary in targets:
				if target.is_empty():
					continue
				var problem: String = _problem(generator.generate(target["chunk"]), level, target["position"])
				if not problem.is_empty():
					return "%s 種子 %d: %s" % [id, world_seed, problem]
	return ""


func test_passage_lands_outside_the_door_facing_it() -> String:
	for id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(id)
		var target: Dictionary = DebugTeleport.to_passage(SEED, id, Vector2i(5, 5))
		var plan: ChunkPlan = LevelData.generator(SEED, id).generate(target["chunk"])
		if plan.passage_room < 0:
			return "%s: 目的地沒有通道" % id
		var problem: String = _problem(plan, level, target["position"])
		if not problem.is_empty():
			return "%s: %s" % [id, problem]
		var room: Rect2i = plan.rooms[plan.passage_room].rect
		var at: Vector2i = DebugTeleport.cell_of(target["position"], level)
		var forward: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, target["yaw"])
		if room.has_point(at) or not room.has_point(at + Vector2i(roundi(forward.x), roundi(forward.z))):
			return "%s: 沒有站在通道房間門外面向它" % id
	return ""


func test_clue_only_in_host_worlds() -> String:
	var escape: EscapePlan = LevelData.escape_plan(SEED)
	for id: String in LevelData.ids():
		var target: Dictionary = DebugTeleport.to_clue(SEED, id, Vector2i.ZERO)
		if target.is_empty() == escape.clue_by_level.has(id):
			return "%s: 線索目的地與 EscapePlan 不符" % id
		if target.is_empty():
			continue
		var plan: ChunkPlan = LevelData.generator(SEED, id).generate(target["chunk"])
		var at: Vector2i = DebugTeleport.cell_of(target["position"], LevelData.level(id))
		if plan.clue_room < 0 or plan.room_at(at.x, at.y) != plan.clue_room:
			return "%s: 沒有落在線索房間" % id
	return ""


func test_exit_lands_in_the_real_exit_chunk() -> String:
	var escape: EscapePlan = LevelData.escape_plan(SEED)
	var target: Dictionary = DebugTeleport.to_exit(SEED)
	if target["level_id"] != escape.level_id or target["chunk"] != escape.chunk:
		return "得到 %s %s" % [target["level_id"], target["chunk"]]
	if target != DebugTeleport.to_exit(SEED):
		return "兩次結果不同"
	return ""


func test_panel_hotkeys_request_teleport_for_its_peer() -> String:
	var panel: DebugPanel = DebugPanel.new()
	panel.peer_id = 3
	panel.setup(SEED, "L0")
	var got: Array = []
	panel.teleport_requested.connect(func(peer_id: int, level_id: String, position: Vector3, _yaw: float) -> void:
		got.append([peer_id, level_id, DebugTeleport.chunk_of(position, LevelData.level(level_id))]))
	_press(panel, KEY_L)
	var ignored_while_closed: bool = got.is_empty()
	_press(panel, KEY_F3)
	_press(panel, KEY_L)
	panel.buttons["previous_world"].pressed.emit()
	panel.free()
	var last: String = LevelData.ids().back()
	if not ignored_while_closed:
		return "面板關閉時不該傳送"
	if got != [[3, "L0", Vector2i(1, 0)], [3, last, Vector2i.ZERO]]:
		return "得到 %s" % str(got)
	return ""


func test_panel_picks_the_player_by_peer_id() -> String:
	var first: Player = preload("res://src/player/player.tscn").instantiate()
	var second: Player = preload("res://src/player/player.tscn").instantiate()
	second.peer_id = 2
	var found: Node3D = DebugPanel.find_player([first, second], 2)
	var missing: Node3D = DebugPanel.find_player([first, second], 9)
	var ok: bool = found == second and missing == null
	first.free()
	second.free()
	return "" if ok else "找錯玩家"


func test_url_has_to_ask_for_the_panel() -> String:
	for search: String in ["?debug", "?debug=1", "?x=1&debug"]:
		if not DebugPanel.asked_by_url(search):
			return "%s 應開啟除錯面板" % search
	for search: String in ["", "?", "?nodebug", "?x=debug", "?debugger=1"]:
		if DebugPanel.asked_by_url(search):
			return "%s 不應開啟除錯面板" % search
	return ""


func _press(panel: DebugPanel, code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	panel._unhandled_key_input(event)
