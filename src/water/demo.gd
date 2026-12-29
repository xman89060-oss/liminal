extends Node3D
## 單獨試玩水域：西邊乾地、中間淹到小腿、東邊深水。地板與牆是 RoomBuilder 的替身。

const DEPTHS: Array[float] = [0.0, 0.4, 1.2]
const ROOM_CELLS: int = 2

var _level: Dictionary = LevelData.level("L3")
var _look: LevelLook = LevelLook.create(_level)
var _label: Label = Label.new()

@onready var _player: Player = $Player


func _ready() -> void:
	var cell: float = _level["cell_size"]
	var height: float = _level["height"]
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = _look.environment(_level["zones"][0])
	add_child(world)
	_build_room(cell, height)
	add_child(WaterBuilder.build(_plan(), _level, _look))
	_player.position = Vector3(cell * 0.7, 0.0, cell * 0.5)
	_player.rotation.y = -PI / 2
	_label.position = Vector2(12, 12)
	_label.add_theme_color_override("font_color", Color.BLACK)
	$UI.add_child(_label)


func _process(_delta: float) -> void:
	var speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	_label.text = "depth %.1f m   speed %.2f m/s   surface %s" % [_player.water_depth, speed, PlayerMotion.surface(_player.water_depth)]


func _plan() -> ChunkPlan:
	var plan: ChunkPlan = ChunkPlan.new()
	plan.cells.resize(MapGenerator.SIZE * MapGenerator.SIZE)
	plan.cells.fill(-1)
	for i: int in DEPTHS.size():
		var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
		room.rect = Rect2i(i * ROOM_CELLS, 0, ROOM_CELLS, ROOM_CELLS)
		room.template = {"water": DEPTHS[i]}
		plan.rooms.append(room)
		for z: int in ROOM_CELLS:
			for x: int in ROOM_CELLS:
				plan.cells[z * MapGenerator.SIZE + i * ROOM_CELLS + x] = i
	for i: int in DEPTHS.size() - 1:
		var x: int = (i + 1) * ROOM_CELLS - 1
		plan.openings[Vector3i(x, 0, MapGenerator.E)] = "open"
		plan.openings[Vector3i(x + 1, 0, MapGenerator.W)] = "open"
	return plan


func _build_room(cell: float, height: float) -> void:
	var length: float = DEPTHS.size() * ROOM_CELLS * cell
	var width: float = ROOM_CELLS * cell
	_box("floor", Vector3(length / 2, -0.1, width / 2), Vector3(length, 0.2, width))
	_box("ceiling", Vector3(length / 2, height + 0.1, width / 2), Vector3(length, 0.2, width))
	for z: float in [0.0, width]:
		_box("wall", Vector3(length / 2, height / 2, z), Vector3(length, height, 0.2))
	for x: float in [0.0, length]:
		_box("wall", Vector3(x, height / 2, width / 2), Vector3(0.2, height, width))
	# 房間之間：第一格留 80% 寬的開口，其餘是牆
	var jamb: float = cell * (1.0 - WaterBuilder.OPEN_RATIO) / 2
	for i: int in range(1, DEPTHS.size()):
		var x: float = i * ROOM_CELLS * cell
		_box("wall", Vector3(x, height / 2, jamb / 2), Vector3(0.2, height, jamb))
		_box("wall", Vector3(x, height / 2, (cell - jamb + width) / 2), Vector3(0.2, height, width - cell + jamb))
	var lamps: MultiMesh = MultiMesh.new()
	lamps.transform_format = MultiMesh.TRANSFORM_3D
	lamps.mesh = _look.lamp_mesh()
	lamps.instance_count = DEPTHS.size() * ROOM_CELLS * ROOM_CELLS
	for i: int in lamps.instance_count:
		var spot: Vector3 = Vector3((i / ROOM_CELLS + 0.5) * cell, height, (i % ROOM_CELLS + 0.5) * cell)
		lamps.set_instance_transform(i, Transform3D(Basis.IDENTITY, spot))
	var instances: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instances.multimesh = lamps
	add_child(instances)


func _box(surface: String, center: Vector3, size: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = center
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh.material = _look.material(surface)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	body.add_child(instance)
	add_child(body)
