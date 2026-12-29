class_name ChunkMesher
extends RefCounted
## 收集四邊形，依 surface 合併成一個 ArrayMesh（一種材質一個 draw call）。
## LevelLook 的材質以世界座標貼圖，所以只產生頂點與法線，省下手機上的建立時間。

class Surface:
	extends RefCounted
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()


var surfaces: Dictionary = {}


## top_left、right、down 以「面向這個面的人」為準；Godot 以順時針為正面。
func quad(surface_name: String, top_left: Vector3, right: Vector3, down: Vector3, normal: Vector3) -> void:
	if not surfaces.has(surface_name):
		surfaces[surface_name] = Surface.new()
	var surface: Surface = surfaces[surface_name]
	var base: int = surface.vertices.size()
	for point: Vector3 in [top_left, top_left + right, top_left + right + down, top_left + down]:
		surface.vertices.append(point)
		surface.normals.append(normal)
	surface.indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


## 四個側面，懸空時加底面。頂面永遠在天花板之上，不建。
func box(surface_name: String, bounds: AABB) -> void:
	var a: Vector3 = bounds.position
	var b: Vector3 = bounds.end
	var x: Vector3 = Vector3(bounds.size.x, 0, 0)
	var z: Vector3 = Vector3(0, 0, bounds.size.z)
	var down: Vector3 = Vector3(0, -bounds.size.y, 0)
	quad(surface_name, Vector3(a.x, b.y, b.z), x, down, Vector3.BACK)
	quad(surface_name, Vector3(b.x, b.y, a.z), -x, down, Vector3.FORWARD)
	quad(surface_name, Vector3(b.x, b.y, b.z), -z, down, Vector3.RIGHT)
	quad(surface_name, Vector3(a.x, b.y, a.z), z, down, Vector3.LEFT)
	if a.y > 0.0:
		quad(surface_name, Vector3(a.x, a.y, b.z), x, -z, Vector3.DOWN)


func mesh(look: LevelLook) -> ArrayMesh:
	var result: ArrayMesh = ArrayMesh.new()
	for surface_name: String in surfaces:
		var surface: Surface = surfaces[surface_name]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surface.vertices
		arrays[Mesh.ARRAY_NORMAL] = surface.normals
		arrays[Mesh.ARRAY_INDEX] = surface.indices
		var index: int = result.get_surface_count()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_name(index, surface_name)
		result.surface_set_material(index, look.material(surface_name))
	return result
