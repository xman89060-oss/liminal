extends Node3D
## 單獨查看門牌與線索：一面長牆依序是門牌、東西座標、南北座標、五種通道塗鴉，地上是世界線索。
## 可走動查看（WASD／左側搖桿、滑鼠／右側拖曳）。

const Strokes: GDScript = preload("res://src/clue/clue_strokes.gd")
const SPACING: float = 2.3
const HEIGHT: float = 3.0


func _ready() -> void:
	var level: Dictionary = LevelData.level("L0")
	var look: LevelLook = LevelLook.create(level)
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = look.environment(level["zones"][0])
	add_child(world)
	var length: float = SPACING * 9
	_box(look.material("floor"), Vector3(length / 2, -0.1, 3), Vector3(length, 0.2, 6))
	_box(look.material("wall"), Vector3(length / 2, HEIGHT / 2, -0.1), Vector3(length, HEIGHT, 0.2))
	var random: RandomNumberGenerator = MapRandom.rng(["clue_demo"])
	var escape: EscapePlan = EscapePlan.new()
	escape.chunk = Vector2i(41, -37)
	var panel: SurfaceTool = SurfaceTool.new()
	panel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plate_ink: SurfaceTool = SurfaceTool.new()
	plate_ink.begin(Mesh.PRIMITIVE_TRIANGLES)
	ClueBuilder.add_plate(panel, plate_ink, ClueBuilder.plate_text(3), ClueBuilder.plate_text(-12), _face(0, ClueBuilder.PLATE_HEIGHT))
	_add(panel, Color("#26221c"))
	_add(plate_ink, Color("#e8e0c4"))
	var ink: SurfaceTool = SurfaceTool.new()
	ink.begin(Mesh.PRIMITIVE_TRIANGLES)
	ClueBuilder.add_writing(ink, "column", escape, _face(1, ClueBuilder.WRITING_HEIGHT), random)
	ClueBuilder.add_writing(ink, "row", escape, _face(2, ClueBuilder.WRITING_HEIGHT), random)
	for i: int in EscapePlan.KINDS.size():
		escape.kind = EscapePlan.KINDS[i]
		ClueBuilder.add_writing(ink, "kind", escape, _face(3 + i, ClueBuilder.WRITING_HEIGHT), random)
	_add(ink, Color("#2b1d15"))
	var token: MeshInstance3D = MeshInstance3D.new()
	token.mesh = ClueBuilder.token_mesh(LevelLook.create(LevelData.level("L3")), random)
	token.position = Vector3(SPACING, 0, 1.0)
	add_child(token)
	var player: Node3D = load("res://src/player/player.tscn").instantiate()
	player.position = Vector3(SPACING, 0, 2.6)
	add_child(player)


func _face(slot: int, height: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3((slot + 0.5) * SPACING, height, ClueBuilder.LIFT))


func _add(tool: SurfaceTool, color: Color) -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	var instance: MeshInstance3D = MeshInstance3D.new()
	var mesh: ArrayMesh = tool.commit()
	mesh.surface_set_material(0, material)
	instance.mesh = mesh
	add_child(instance)


func _box(material: Material, center: Vector3, size: Vector3) -> void:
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
	add_child(body)
