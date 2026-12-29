class_name PassageMesh
extends RefCounted
## 把同材質的面合併成一個 surface，控制 draw call。貼圖用世界座標投影，只需要法線。

var _tools: Dictionary = {}


func box(material: Material, center: Vector3, size: Vector3) -> void:
	var half: Vector3 = size / 2.0
	for normal: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		var up: Vector3 = Vector3.UP if normal.y == 0.0 else Vector3(0.0, 0.0, -normal.y)
		var u: Vector3 = up.cross(normal) * half
		var v: Vector3 = up * half
		var middle: Vector3 = center + normal * half
		quad(material, [middle - u + v, middle + u + v, middle + u - v, middle - u - v], normal)


## 四個點須依正面看去的順時針順序。
func quad(material: Material, points: Array, normal: Vector3) -> void:
	triangle(material, points[0], points[1], points[2], normal)
	triangle(material, points[0], points[2], points[3], normal)


func triangle(material: Material, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	if not _tools.has(material):
		var created: SurfaceTool = SurfaceTool.new()
		created.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[material] = created
	var tool: SurfaceTool = _tools[material]
	for point: Vector3 in [a, b, c]:
		tool.set_normal(normal)
		tool.add_vertex(point)


func commit() -> MeshInstance3D:
	var mesh: ArrayMesh = ArrayMesh.new()
	for material: Material in _tools:
		var tool: SurfaceTool = _tools[material]
		tool.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	return instance
