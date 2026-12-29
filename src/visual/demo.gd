extends Node3D
## 單獨查看 LevelLook 的小房間。左右鍵換世界、上下鍵換區域；觸控點左半／右半分別換世界／區域。

const ROOM_CELLS: int = 8

var _level_ids: Array[String] = LevelData.ids()
var _level_index: int = 0
var _zone_index: int = 0
var _room: Node3D
var _camera: Camera3D = Camera3D.new()
var _world: WorldEnvironment = WorldEnvironment.new()
var _label: Label = Label.new()


func _ready() -> void:
	_camera.fov = 75.0
	add_child(_camera)
	add_child(_world)
	_label.position = Vector2(12, 12)
	add_child(_label)
	show_look(0, 0)


func _process(_delta: float) -> void:
	_camera.rotation.y = sin(Time.get_ticks_msec() * 0.00025) * 0.7


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_right"):
		show_look(_level_index + 1, 0)
	elif event.is_action_pressed("ui_left"):
		show_look(_level_index - 1, 0)
	elif event.is_action_pressed("ui_down"):
		show_look(_level_index, _zone_index + 1)
	elif event.is_action_pressed("ui_up"):
		show_look(_level_index, _zone_index - 1)
	elif event is InputEventScreenTouch and event.pressed:
		if event.position.x < get_viewport().get_visible_rect().size.x * 0.5:
			show_look(_level_index + 1, 0)
		else:
			show_look(_level_index, _zone_index + 1)


func show_look(level_index: int, zone_index: int) -> void:
	_level_index = posmod(level_index, _level_ids.size())
	var level: Dictionary = LevelData.level(_level_ids[_level_index])
	var zones: Array = level["zones"]
	_zone_index = posmod(zone_index, zones.size())
	var look: LevelLook = LevelLook.create(level)
	_world.environment = look.environment(zones[_zone_index])
	if _room != null:
		_room.queue_free()
	_room = _build_room(level, look)
	add_child(_room)
	var cell: float = level["cell_size"]
	_camera.position = Vector3(ROOM_CELLS * cell * 0.5, 1.6, (ROOM_CELLS - 0.6) * cell)
	_label.text = "%s / %s" % [level["id"], zones[_zone_index]["id"]]


## 替身房間：地板、天花板、四面牆、幾道隔牆與柱子，加上頂燈。
func _build_room(level: Dictionary, look: LevelLook) -> Node3D:
	var root: Node3D = Node3D.new()
	var cell: float = level["cell_size"]
	var height: float = level["height"]
	var side: float = ROOM_CELLS * cell
	var mid: float = side * 0.5
	_box(root, look, "floor", Vector3(mid, -0.1, mid), Vector3(side, 0.2, side))
	_box(root, look, "ceiling", Vector3(mid, height + 0.1, mid), Vector3(side, 0.2, side))
	for wall: Array in [[mid, 0.0, side, 0.2], [mid, side, side, 0.2], [0.0, mid, 0.2, side], [side, mid, 0.2, side], [cell * 2.5, cell * 5.0, cell, 0.2], [cell * 6.0, cell * 4.5, 0.2, cell * 3.0], [cell * 4.0, cell * 3.0, cell * 2.0, 0.2]]:
		_box(root, look, "wall", Vector3(wall[0], height * 0.5, wall[1]), Vector3(wall[2], height, wall[3]))
		_box(root, look, "trim", Vector3(wall[0], 0.05, wall[1]), Vector3(wall[2] + 0.04, 0.1, wall[3] + 0.04))
	_box(root, look, "pillar", Vector3(cell * 3.0, height * 0.5, cell * 6.0), Vector3(0.5, height, 0.5))
	_box(root, look, "prop", Vector3(cell * 5.0, 0.4, cell * 5.5), Vector3(0.8, 0.8, 0.8))
	var lamps: MultiMesh = MultiMesh.new()
	lamps.transform_format = MultiMesh.TRANSFORM_3D
	lamps.mesh = look.lamp_mesh()
	lamps.instance_count = ROOM_CELLS * ROOM_CELLS
	for i: int in lamps.instance_count:
		var position_at: Vector3 = Vector3((i % ROOM_CELLS + 0.5) * cell, height, (i / ROOM_CELLS + 0.5) * cell)
		lamps.set_instance_transform(i, Transform3D(Basis.IDENTITY, position_at))
	var instances: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instances.multimesh = lamps
	root.add_child(instances)
	return root


func _box(root: Node3D, look: LevelLook, surface: String, center: Vector3, size: Vector3) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh.material = look.material(surface)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = center
	root.add_child(instance)
