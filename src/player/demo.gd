extends Node3D
## 單獨試玩用的小房間：一面開了 1.2 m 門的牆、一根柱子、一塊淺水區。

var _steps: int = 0


func _ready() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(12, 1, 12), Color("#b5a464"))
	for side: float in [-6.0, 6.0]:
		_box(Vector3(side, 1.5, 0), Vector3(0.2, 3, 12), Color("#cdbd7a"))
		_box(Vector3(0, 1.5, side), Vector3(12, 3, 0.2), Color("#cdbd7a"))
	for x: float in [-3.3, 3.3]:
		_box(Vector3(x, 1.5, -2), Vector3(5.4, 3, 0.2), Color("#a89855"))
	_box(Vector3(2.5, 1.5, 1.5), Vector3(0.6, 3, 0.6), Color("#a89855"))
	_water(Vector3(-3.5, 0, 2.5), Vector3(3, 1, 3))
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	add_child(sun)
	var label: Label = Label.new()
	label.text = "WASD / left stick: move   mouse / right drag: look   Shift / push far: run"
	label.position = Vector2(12, 12)
	$UI.add_child(label)
	$Player.stepped.connect(func(surface: String) -> void:
		_steps += 1
		label.text = "step %d (%s)" % [_steps, surface])


func _box(center: Vector3, size: Vector3, color: Color) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.position = center
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.add_child(_mesh(size, color))
	add_child(body)


## WaterBuilder 的替身：進出時設定玩家的 water_depth。
func _water(center: Vector3, size: Vector3) -> void:
	var area: Area3D = Area3D.new()
	area.position = center
	area.collision_layer = 4
	area.collision_mask = 2
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	var surface: MeshInstance3D = _mesh(Vector3(size.x, 0.02, size.z), Color("#4f7f86"))
	surface.position.y = 0.01
	area.add_child(surface)
	area.body_entered.connect(func(body: Node3D) -> void:
		if body is Player:
			body.water_depth = 0.8)
	area.body_exited.connect(func(body: Node3D) -> void:
		if body is Player:
			body.water_depth = 0.0)
	add_child(area)


func _mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	instance.mesh = mesh
	return instance
