extends Node3D
## 單獨查看家具：把一個世界裡有家具的房間排成一列，可走進去看。
## 牆與地板只是 RoomBuilder 的替身。PageDown／PageUp 或左上角按鈕換世界。

const PLAYER: PackedScene = preload("res://src/player/player.tscn")
const WALL_THICKNESS: float = 0.2

var _level_ids: Array[String] = []
var _index: int = 0
var _room: Node3D
var _player: Player
var _world: WorldEnvironment = WorldEnvironment.new()
var _button: Button = Button.new()


func _ready() -> void:
	for level_id: String in LevelData.ids():
		if not furnished(level_id).is_empty():
			_level_ids.append(level_id)
	add_child(_world)
	_player = PLAYER.instantiate()
	add_child(_player)
	var ui: CanvasLayer = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	_button.position = Vector2(12, 12)
	_button.focus_mode = Control.FOCUS_NONE
	_button.pressed.connect(func() -> void: show_level(_index + 1))
	ui.add_child(_button)
	show_level(0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_page_down"):
		show_level(_index + 1)
	elif event.is_action_pressed("ui_page_up"):
		show_level(_index - 1)


## 有家具可看的房間模板。
static func furnished(level_id: String) -> Array:
	var level: Dictionary = LevelData.level(level_id)
	var out: Array = []
	for template: Dictionary in LevelData.rooms(level_id):
		if not PropBuilder.collect(gallery([template]), level).surfaces.is_empty():
			out.append(template)
	return out


## 房間由西向東排開，南面整排開放。
static func gallery(templates: Array) -> ChunkPlan:
	var plan: ChunkPlan = ChunkPlan.new()
	var x: int = 0
	for template: Dictionary in templates:
		var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
		room.template = template
		room.seed = MapRandom.mix([template["id"]])
		room.rect = Rect2i(x, 0, int(template["footprint"][0]), int(template["footprint"][1]))
		for i: int in range(room.rect.position.x, room.rect.end.x):
			plan.openings[Vector3i(i, room.rect.end.y - 1, MapGenerator.S)] = "wide"
		plan.rooms.append(room)
		x = room.rect.end.x + 1
	return plan


func show_level(index: int) -> void:
	_index = posmod(index, _level_ids.size())
	var level: Dictionary = LevelData.level(_level_ids[_index])
	var look: LevelLook = LevelLook.create(level)
	_world.environment = look.environment(level["zones"][0])
	if _room != null:
		_room.queue_free()
	var plan: ChunkPlan = gallery(furnished(level["id"]))
	_room = _build_shell(plan, level, look)
	var props: Node3D = PropBuilder.build(plan, level, look)
	_room.add_child(props)
	add_child(_room)
	var cell: float = level["cell_size"]
	var first: Rect2i = plan.rooms[0].rect
	_player.position = Vector3(first.get_center().x * cell, 0, (first.end.y + 0.7) * cell)
	_player.velocity = Vector3.ZERO
	_button.text = "%s - next world" % level["id"]


func _build_shell(plan: ChunkPlan, level: Dictionary, look: LevelLook) -> Node3D:
	var shell: Node3D = Node3D.new()
	var cell: float = level["cell_size"]
	var height: float = level["height"]
	var end: Rect2i = plan.rooms[-1].rect
	var width: float = (end.end.x + 4) * cell
	_box(shell, Vector3(width / 2 - 2 * cell, -0.1, 4 * cell), Vector3(width, 0.2, 16 * cell), look.material("floor"))
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		for z: int in range(room.rect.position.y, room.rect.end.y):
			for x: int in range(room.rect.position.x, room.rect.end.x):
				for dir: int in 4:
					var step: Vector2i = MapGenerator.STEP[dir]
					if room.rect.has_point(Vector2i(x, z) + step) or plan.openings.has(Vector3i(x, z, dir)):
						continue
					var middle: Vector2 = (Vector2(x, z) + Vector2(0.5, 0.5) + Vector2(step) * 0.5) * cell
					var size: Vector3 = Vector3(cell, height, WALL_THICKNESS) if step.x == 0 else Vector3(WALL_THICKNESS, height, cell)
					_box(shell, Vector3(middle.x, height / 2, middle.y), size, look.material("wall"))
	return shell


func _box(parent: Node3D, center: Vector3, size: Vector3, material: Material) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = center
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var instance: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	body.add_child(instance)
	parent.add_child(body)
