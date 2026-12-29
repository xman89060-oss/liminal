extends Node3D
## 單獨查看通道：在真正生成的通道房間裡切換外觀與世界。走進通道會顯示訊息並回到起點。

const DEMO_SEED: int = 5

var _level_ids: Array[String] = LevelData.ids()
var _level_index: int = 0
var _kind_index: int = 0
var _world: Node3D
var _player: Player
var _start: Transform3D
var _label: Label = Label.new()
var _environment: WorldEnvironment = WorldEnvironment.new()


func _ready() -> void:
	add_child(_environment)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var box: VBoxContainer = VBoxContainer.new()
	box.position = Vector2(12, 12)
	layer.add_child(box)
	box.add_child(_label)
	_add_button(box, "Next passage", func() -> void: show_passage(_level_index, _kind_index + 1))
	_add_button(box, "Next level", func() -> void: show_passage(_level_index + 1, _kind_index))
	show_passage(0, 0)


func show_passage(level_index: int, kind_index: int) -> void:
	_level_index = posmod(level_index, _level_ids.size())
	_kind_index = posmod(kind_index, EscapePlan.KINDS.size())
	var level: Dictionary = LevelData.level(_level_ids[_level_index])
	var look: LevelLook = LevelLook.create(level)
	_environment.environment = look.environment(level["zones"][0])
	if _world != null:
		_world.queue_free()
	_world = Node3D.new()
	add_child(_world)

	var plan: ChunkPlan = sample_plan(level, _kind_index)
	_world.add_child(RoomBuilder.build(plan, level, look))
	var passage: Node3D = PassageBuilder.build(plan, level, look)
	_world.add_child(passage)
	for child: Node in passage.get_node("Pivot").get_children():
		if child is PassageTrigger:
			child.entered.connect(_on_entered)

	_start = start_transform(plan, level)
	_player = (load("res://src/player/player.tscn") as PackedScene).instantiate()
	_player.transform = _start
	_world.add_child(_player)
	_label.text = "%s  %s: walk into it" % [level["id"], plan.passage_kind]


static func sample_plan(level: Dictionary, kind_index: int) -> ChunkPlan:
	var generator: MapGenerator = LevelData.generator(DEMO_SEED, level["id"])
	var plan: ChunkPlan = generator.generate(generator.passage_chunk_for(Vector2i(3, 3)))
	plan.passage_kind = EscapePlan.KINDS[kind_index]
	return plan


## 起點在通道正前方（地洞則朝房間中央退開），面向通道。
static func start_transform(plan: ChunkPlan, level: Dictionary) -> Transform3D:
	var cell: float = level["cell_size"]
	var rect: Rect2i = plan.rooms[plan.passage_room].rect
	var room: Rect2 = Rect2(Vector2(rect.position) * cell, Vector2(rect.size) * cell).grow(-0.5)
	var placement: Transform3D = PassagePlacement.find(plan, level)
	var target: Vector3 = placement.origin
	var start: Vector3
	if plan.passage_kind == "hole":
		var away: Vector3 = Vector3(room.get_center().x, 0.0, room.get_center().y) - target
		start = target + (Vector3.RIGHT if away.length() < 0.1 else away.normalized()) * 1.8
	else:
		var x: float = PassageBuilder.DOOR_OFFSET if plan.passage_kind == "door" else 0.0
		var depth: float = PassagePlacement.inset(cell) + PassagePlacement.footprint_size(plan.passage_kind, cell).y
		target = placement * Vector3(x, 0.0, 0.0)
		start = placement * Vector3(x, 0.0, depth + 1.8)
	start.x = clampf(start.x, room.position.x, room.end.x)
	start.z = clampf(start.z, room.position.y, room.end.y)
	var yaw: float = atan2(start.x - target.x, start.z - target.z)
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(start.x, 0.05, start.z))


func _on_entered(peer_id: int, plan: ChunkPlan) -> void:
	_label.text = "entered: %s (peer %d)" % [plan.passage_kind, peer_id]
	_player.transform = _start
	_player.velocity = Vector3.ZERO


func _add_button(parent: Control, text: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(180, 64)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
