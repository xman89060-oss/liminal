extends RefCounted

const SEEDS: Array[int] = [1, 20261229, -77]


## 每個世界抽幾個生成器實際產生的通道 chunk，含各種旋轉與開口。
func _plans(level_id: String, count: int = 4) -> Array[ChunkPlan]:
	var out: Array[ChunkPlan] = []
	for world_seed: int in SEEDS:
		var generator: MapGenerator = LevelData.generator(world_seed, level_id)
		var region: int = int(LevelData.level(level_id)["passage_region"])
		for i: int in count:
			out.append(generator.generate(generator.passage_chunk_for(Vector2i((i - 2) * region, i * region))))
	return out


func _trigger(node: Node3D) -> PassageTrigger:
	for child: Node in node.get_node("Pivot").get_children():
		if child is PassageTrigger:
			return child
	return null


func _local_zones(plan: ChunkPlan, level: Dictionary) -> Array[Rect2]:
	return PassagePlacement.door_zones(plan, level["cell_size"])


func test_chunk_without_passage_builds_nothing() -> String:
	var plan: ChunkPlan = ChunkPlan.new()
	var level: Dictionary = LevelData.level("L0")
	return "" if PassageBuilder.build(plan, level, LevelLook.create(level)) == null else "沒有通道時應回傳 null"


func test_every_kind_fits_every_level_without_blocking_doors() -> String:
	for level_id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(level_id)
		var cell_size: float = level["cell_size"]
		var look: LevelLook = LevelLook.create(level)
		for plan: ChunkPlan in _plans(level_id):
			if plan.passage_room < 0 or _local_zones(plan, level).is_empty():
				return "%s %s: 通道房間應存在且有開口" % [level_id, plan.coord]
			var rect: Rect2i = plan.rooms[plan.passage_room].rect
			var room: Rect2 = Rect2(Vector2(rect.position) * cell_size, Vector2(rect.size) * cell_size)
			for kind: String in EscapePlan.KINDS:
				plan.passage_kind = kind
				var where: String = "%s %s %s" % [level_id, plan.coord, kind]
				var footprint: Rect2 = PassagePlacement.footprint(kind, PassagePlacement.find(plan, level), cell_size)
				if not room.grow(0.001).encloses(footprint):
					return where + ": 超出房間"
				for zone: Rect2 in _local_zones(plan, level):
					if zone.intersection(footprint).get_area() > 0.001:
						return where + ": 擋住門口"
				var node: Node3D = PassageBuilder.build(plan, level, look)
				var error: String = _check_node(node, footprint, level)
				node.free()
				if not error.is_empty():
					return where + ": " + error
	return ""


func _check_node(node: Node3D, footprint: Rect2, level: Dictionary) -> String:
	var pivot: Node3D = node.get_node("Pivot")
	var trigger: PassageTrigger = _trigger(node)
	if trigger == null or not trigger.is_in_group("passages") or trigger.collision_layer != 4 or trigger.collision_mask != 2:
		return "觸發區缺少或設定錯誤"
	if trigger.get_child_count() != 1:
		return "觸發區應有一個形狀"
	var center: Vector3 = pivot.transform * (trigger.get_child(0) as Node3D).position
	if not footprint.has_point(Vector2(center.x, center.z)):
		return "觸發區不在通道上"
	var surfaces: int = 0
	var vertices: int = 0
	var bounds: AABB = AABB()
	for child: Node in pivot.get_children():
		if child is MeshInstance3D:
			var mesh: ArrayMesh = child.mesh
			surfaces += mesh.get_surface_count()
			for i: int in mesh.get_surface_count():
				vertices += mesh.surface_get_array_len(i)
			bounds = pivot.transform * mesh.get_aabb()
		elif child is StaticBody3D and child.collision_layer != 1:
			return "碰撞體應在世界層"
	if surfaces < 1 or surfaces > 5 or vertices > 3000:
		return "超出預算：surface %d、頂點 %d" % [surfaces, vertices]
	var height: float = level["height"]
	if bounds.position.y < -0.001 or bounds.end.y > height + 0.001:
		return "超出地板或天花板"
	var allowed: Rect2 = footprint.grow(float(level["cell_size"]) * 0.05 + 0.1)
	if not allowed.encloses(Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)):
		return "外形超出宣告的佔地"
	return ""


func test_faces_point_outward() -> String:
	var mesh: PassageMesh = PassageMesh.new()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	mesh.box(material, Vector3(1, 2, 3), Vector3(1, 2, 4))
	var instance: MeshInstance3D = mesh.commit()
	var arrays: Array = instance.mesh.surface_get_arrays(0)
	instance.free()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if points.size() != 36:
		return "一個盒子應有 36 個頂點"
	for i: int in range(0, points.size(), 3):
		var winding: Vector3 = (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		var outward: float = (points[i] - Vector3(1, 2, 3)).dot(normals[i])
		# Godot 以順時針為正面
		if winding.dot(normals[i]) < 0.99 or outward <= 0.0:
			return "第 %d 個三角形朝向錯誤" % (i / 3)
	return ""


func test_same_seed_same_placement() -> String:
	for kind: String in EscapePlan.KINDS:
		var level: Dictionary = LevelData.level("L0")
		var first: Array[ChunkPlan] = _plans("L0", 2)
		var second: Array[ChunkPlan] = _plans("L0", 2)
		for i: int in first.size():
			first[i].passage_kind = kind
			second[second.size() - 1 - i].passage_kind = kind
		for i: int in range(first.size() - 1, -1, -1):
			if PassagePlacement.find(first[i], level) != PassagePlacement.find(second[i], level):
				return kind + ": 相同種子的位置不同"
	return ""


func test_appearance_does_not_reveal_destination() -> String:
	var level: Dictionary = LevelData.level("L0")
	var look: LevelLook = LevelLook.create(level)
	var plan: ChunkPlan = _plans("L0", 1)[0]
	for kind: String in EscapePlan.KINDS:
		plan.passage_kind = kind
		var shapes: Array = []
		for to: String in ["L1", "ESCAPE"]:
			plan.passage_to = to
			var node: Node3D = PassageBuilder.build(plan, level, look)
			var instance: MeshInstance3D = node.get_node("Pivot").get_child(0)
			var arrays: Array = []
			for i: int in instance.mesh.get_surface_count():
				arrays.append([instance.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX], instance.mesh.surface_get_material(i)])
			shapes.append([node.get_node("Pivot").transform, arrays])
			node.free()
		if shapes[0] != shapes[1]:
			return kind + ": 目的地改變了外觀"
	return ""


func test_trigger_reports_peer_and_plan() -> String:
	var plan: ChunkPlan = ChunkPlan.new()
	var trigger: PassageTrigger = PassageTrigger.new(plan)
	var received: Array = []
	trigger.entered.connect(func(peer_id: int, from: ChunkPlan) -> void: received.append([peer_id, from]))
	var player: Player = (load("res://src/player/player.tscn") as PackedScene).instantiate()
	player.peer_id = 3
	var other: Node3D = Node3D.new()
	trigger._on_body_entered(other)
	trigger._on_body_entered(player)
	other.free()
	player.free()
	trigger.free()
	return "" if received == [[3, plan]] else "應只回報玩家的 peer_id 與 plan，實際為 %s" % [received]


func test_wrong_wall_is_visibly_different_and_cached() -> String:
	for level_id: String in LevelData.ids():
		var level: Dictionary = LevelData.level(level_id)
		var original: Color = Color.from_string(level["theme"]["wall"], Color.BLACK)
		var wrong: Color = PassageBuilder.wrong_color(original)
		if Vector3(wrong.r - original.r, wrong.g - original.g, wrong.b - original.b).length() < 0.08:
			return level_id + ": 錯色牆與原色太接近"
		if level["theme"]["wall"] != LevelData.level(level_id)["theme"]["wall"]:
			return level_id + ": 不可修改樓層資料"
	var sample: Dictionary = LevelData.level("L0")
	var color_before: String = sample["theme"]["wall"]
	var material: Material = PassageBuilder.wrong_wall_material(sample)
	if material != PassageBuilder.wrong_wall_material(sample) or sample["theme"]["wall"] != color_before:
		return "應快取材質且不改動傳入的資料"
	return "" if material != LevelLook.create(sample).material("wall") else "不可改到原本的牆材質"
