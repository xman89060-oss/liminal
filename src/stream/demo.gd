extends Node3D
## 俯視觀察 chunk 的載入與卸載，用色塊代替實際房間。
## 點一下（或觸控）與方向鍵改變前進方向。

const SEED: int = 1
const LEVEL_ID: String = "L0"
const SPEED: float = 40.0

var _streamer: ChunkStreamer = ChunkStreamer.new()
var _camera: Camera3D = Camera3D.new()
var _marker: MeshInstance3D
var _label: Label = Label.new()
var _heading: Vector3 = Vector3(1, 0, 0.4).normalized()
var _chunk_size: float = MapGenerator.SIZE * float(LevelData.level(LEVEL_ID)["cell_size"])


func _ready() -> void:
	_streamer.builders = [_build_stand_in]
	_streamer.look_factory = func(_level: Dictionary) -> Object: return null
	add_child(_streamer)
	_streamer.setup(SEED, LEVEL_ID)
	_marker = _box(Color.WHITE, 8.0)
	add_child(_marker)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = _chunk_size * 9
	_camera.rotation_degrees.x = -90
	add_child(_camera)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.add_child(_label)
	add_child(layer)


func _process(delta: float) -> void:
	var keys: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if keys != Vector2.ZERO:
		_heading = Vector3(keys.x, 0, keys.y).normalized()
	_marker.position += _heading * SPEED * delta
	_camera.position = _marker.position + Vector3(0, 100, 0)
	_streamer.set_viewers({1: _marker.position})
	_label.text = "chunks: %d  ready here: %s" % [_streamer.get_child_count(), _streamer.is_ready_at(_marker.position)]


func _unhandled_input(event: InputEvent) -> void:
	# 觸控會模擬成滑鼠事件，不必另外處理。
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	var offset: Vector3 = _camera.project_ray_origin(click.position) - _marker.position
	offset.y = 0
	if not offset.is_zero_approx():
		_heading = offset.normalized()


## 色塊顏色代表區域；紅色方塊是通道，黃色方塊是線索。
func _build_stand_in(plan: ChunkPlan, level: Dictionary, _look: Object) -> Node3D:
	var root: Node3D = Node3D.new()
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE * _chunk_size * 0.95
	var hue: float = float(level["zones"].find(plan.zone)) / level["zones"].size()
	plane.material = _flat(Color.from_hsv(hue, 0.5, 0.45 + 0.1 * posmod(plan.coord.x + plan.coord.y, 2)))
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(0.5, 0, 0.5) * _chunk_size
	root.add_child(floor_mesh)
	for mark: Array in [[plan.passage_room, Color.RED], [plan.clue_room, Color.YELLOW]]:
		if mark[0] >= 0:
			var box: MeshInstance3D = _box(mark[1], 6.0)
			var center: Vector2 = Rect2(plan.rooms[mark[0]].rect).get_center() * float(level["cell_size"])
			box.position = Vector3(center.x, 3, center.y)
			root.add_child(box)
	return root


func _box(color: Color, size: float) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3.ONE * size
	mesh.material = _flat(color)
	var result: MeshInstance3D = MeshInstance3D.new()
	result.mesh = mesh
	return result


func _flat(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
