extends RefCounted
## 高低差裡的玩家、水池與球池（M6-B）。

const SIZE: int = MapGenerator.SIZE
const PLAYER: PackedScene = preload("res://src/player/player.tscn")

const PIT: Dictionary = {"type": "pit", "rect": [2, 2, 3, 3], "depth": 1.0, "ramps": ["S"]}
const DAIS: Dictionary = {"type": "platform", "rect": [3, 3, 2, 2], "height": 0.9, "ramps": ["N", "E"]}
const POOL: Dictionary = {"type": "pit", "rect": [2, 2, 3, 3], "depth": 1.2, "ramps": ["S"], "fill": "water"}


func _level() -> Dictionary:
	return LevelData.level("L0")


## 整個 chunk 四個 8×8 房間，relief 放在西北那間。
func _plan(features: Array, turn: int = 0, layout: String = "empty") -> ChunkPlan:
	var plan: ChunkPlan = ChunkPlan.new()
	plan.cells.resize(SIZE * SIZE)
	for i: int in 4:
		var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
		room.rect = Rect2i(i % 2 * 8, i / 2 * 8, 8, 8)
		room.template = {"footprint": [8.0, 8.0]}
		if i == 0:
			room.template["relief"] = features
			room.template["layout"] = layout
			room.rotation = turn
		plan.rooms.append(room)
		for z: int in room.rect.size.y:
			for x: int in room.rect.size.x:
				plan.cells[(room.rect.position.y + z) * SIZE + room.rect.position.x + x] = i
	return plan


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _add(node: Node3D) -> void:
	_tree().root.add_child(node)
	for i: int in 2:
		await _tree().physics_frame


func _remove(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.free()


## 從坑邊走下去再走回來：到得了坑底、下坡不騰空、上得來。
func test_player_walks_into_the_pit_and_back() -> String:
	var level: Dictionary = _level()
	var plan: ChunkPlan = _plan([PIT])
	var chunk: Node3D = RoomBuilder.build(plan, level, LevelLook.create(level))
	await _add(chunk)
	# 坑在 x 8～20、z 8～20，坡道在南側；面向北走下去
	var player: Player = PLAYER.instantiate()
	player.position = Vector3(14, 0.01, 22)
	await _add(player)
	var result: String = await _walk(player, 14.0, -1.0, "下去")
	if result.is_empty() and absf(player.position.y + 1.0) > 0.05:
		result = "走不到坑底，y = %.2f" % player.position.y
	if result.is_empty():
		result = await _walk(player, 22.0, 1.0, "上來")
	if result.is_empty() and absf(player.position.y) > 0.05:
		result = "走不回地面，y = %.2f" % player.position.y
	_remove(player)
	_remove(chunk)
	return result


func test_player_walks_onto_the_platform() -> String:
	var level: Dictionary = _level()
	var plan: ChunkPlan = _plan([DAIS])
	var chunk: Node3D = RoomBuilder.build(plan, level, LevelLook.create(level))
	await _add(chunk)
	# 高台在 x 12～20、z 12～20，北側坡道往北伸 2.25 m；面向南走上去
	var player: Player = PLAYER.instantiate()
	player.position = Vector3(16, 0.01, 7)
	player.rotation.y = PI
	await _add(player)
	var result: String = await _walk(player, 16.0, 1.0, "上台")
	if result.is_empty() and absf(player.position.y - 0.9) > 0.05:
		result = "走不上高台，y = %.2f" % player.position.y
	_remove(player)
	_remove(chunk)
	return result


## 朝 sign 方向（+Z 為 1）走到 target_z；中途騰空超過兩個影格算失敗。
func _walk(player: Player, target_z: float, sign_z: float, label: String) -> String:
	player.rotation.y = PI if sign_z > 0.0 else 0.0
	Input.action_press("move_forward")
	var airborne: int = 0
	var worst: int = 0
	for i: int in 600:
		await _tree().physics_frame
		airborne = 0 if player.is_on_floor() else airborne + 1
		worst = maxi(worst, airborne)
		if (player.position.z - target_z) * sign_z >= 0.0:
			break
	Input.action_release("move_forward")
	await _tree().physics_frame
	if (player.position.z - target_z) * sign_z < -0.1:
		return "%s時卡在 %s" % [label, player.position]
	return "" if worst <= 2 else "%s時騰空 %d 影格" % [label, worst]


func test_pool_water_records_its_depth() -> String:
	var level: Dictionary = _level()
	var plan: ChunkPlan = _plan([POOL])
	var root: Node3D = WaterBuilder.build(plan, level, LevelLook.create(level))
	var arrays: Array = (root.get_node("Surface") as MeshInstance3D).mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var depths: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var area: WaterArea = root.find_children("*", "Area3D", false, false)[0]
	var box: BoxShape3D = (area.get_child(0) as CollisionShape3D).shape
	var result: String = ""
	var deepest: float = 0.0
	for i: int in vertices.size():
		var ground: float = RoomRelief.height_at(plan, level, Vector2(vertices[i].x, vertices[i].z).move_toward(Vector2(14, 14), 0.002))
		deepest = maxf(deepest, depths[i].x)
		if not is_equal_approx(vertices[i].y, -0.12) or absf(depths[i].x - maxf(-0.12 - ground, 0.0)) > 0.01:
			result = "頂點 %s 水深 %.2f，地面 %.2f" % [vertices[i], depths[i].x, ground]
	if result.is_empty() and not is_equal_approx(deepest, 1.08):
		result = "最深應為 1.08，實際 %.2f" % deepest
	if result.is_empty() and (not is_equal_approx(box.size.y, 1.08) or not is_equal_approx(area.position.y, -0.66)):
		result = "水域範圍錯誤 %s %s" % [area.position, box.size]
	root.free()
	return result


func test_flat_water_records_its_depth() -> String:
	var plan: ChunkPlan = _plan([])
	plan.rooms[0].template = {"water": 0.8}
	var root: Node3D = WaterBuilder.build(plan, LevelData.level("L3"), LevelLook.create(LevelData.level("L3")))
	var arrays: Array = (root.get_node("Surface") as MeshInstance3D).mesh.surface_get_arrays(0)
	root.free()
	for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV2]:
		if not is_equal_approx(uv.x, 0.8):
			return "平底水池的 UV2.x 應為水深，實際 %.2f" % uv.x
	return ""


## 水深跟著腳底走；球池的腳步聲是 balls。
func test_wading_depth_follows_the_feet() -> String:
	var level: Dictionary = _level()
	var plan: ChunkPlan = _plan([POOL.merged({"fill": "balls"}, true)])
	var root: Node3D = WaterBuilder.build(plan, level, LevelLook.create(level))
	await _add(root)
	if not root.has_node("Balls") or root.has_node("Surface"):
		_remove(root)
		return "球池應只有球面"
	var player: Player = PLAYER.instantiate()
	player.set_input_enabled(false)
	player.position = Vector3(14, -1.2, 12)
	await _add(player)
	player.set_physics_process(false)
	var seen: Array[String] = []
	for feet: float in [-1.2, -0.5, 0.0]:
		player.position.y = feet
		for i: int in 4:
			await _tree().physics_frame
		seen.append("%.2f %s" % [player.water_depth, PlayerMotion.surface(player.water_depth, player.wade_surface)])
	_remove(player)
	_remove(root)
	var expected: Array[String] = ["1.00 balls", "0.30 balls", "0.00 floor"]
	return "" if seen == expected else "水深變化 %s，應為 %s" % [seen, expected]


func test_player_keeps_to_slopes() -> String:
	var player: Player = PLAYER.instantiate()
	var snap: float = player.floor_snap_length
	player.free()
	return "" if is_equal_approx(snap, 0.35) else "floor_snap_length = %.2f" % snap
