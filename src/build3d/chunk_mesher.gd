class_name ChunkMesher
extends RefCounted
## 收集四邊形，依 surface 合併成一個 ArrayMesh（一種材質一個 draw call）。
## LevelLook 的材質以世界座標貼圖，所以只產生頂點與法線，省下手機上的建立時間。

class Surface:
	extends RefCounted
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	## 只有 patch() 會填；與 vertices 等長時才寫進 mesh
	var uvs: PackedVector2Array = PackedVector2Array()


var surfaces: Dictionary = {}


## top_left、right、down 以「面向這個面的人」為準；Godot 以順時針為正面。
func quad(surface_name: String, top_left: Vector3, right: Vector3, down: Vector3, normal: Vector3) -> void:
	var surface: Surface = _surface(surface_name)
	var base: int = surface.vertices.size()
	for point: Vector3 in [top_left, top_left + right, top_left + right + down, top_left + down]:
		surface.vertices.append(point)
		surface.normals.append(normal)
	surface.indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


## 各角自帶法線與 UV 的四邊形（圓管、斜面用）。角要依序繞一圈，順逆不拘，正面由法線決定。
## 面積為零的三角形略過。同一個 surface 不可混用 quad() 與 patch()。
func patch(surface_name: String, corners: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])) -> void:
	var surface: Surface = _surface(surface_name)
	surface.uvs.append_array(uvs)
	_append(surface, corners, normals)


## 和 patch() 一樣，但四角共用法線、不帶 UV（以世界座標貼圖的坡面與側面），可以和 quad() 混用。
func poly(surface_name: String, corners: PackedVector3Array, normal: Vector3) -> void:
	_append(_surface(surface_name), corners, PackedVector3Array([normal, normal, normal, normal]))


func _surface(surface_name: String) -> Surface:
	if not surfaces.has(surface_name):
		surfaces[surface_name] = Surface.new()
	return surfaces[surface_name]


func _append(surface: Surface, corners: PackedVector3Array, normals: PackedVector3Array) -> void:
	var base: int = surface.vertices.size()
	surface.vertices.append_array(corners)
	surface.normals.append_array(normals)
	for triangle: Vector3i in [Vector3i(0, 1, 2), Vector3i(0, 2, 3)]:
		var a: Vector3 = corners[triangle.x]
		var facing: Vector3 = (corners[triangle.y] - a).cross(corners[triangle.z] - a)
		if facing.length_squared() < 1e-12:
			continue
		var front: bool = facing.dot(normals[triangle.x] + normals[triangle.y] + normals[triangle.z]) < 0.0
		surface.indices.append_array(PackedInt32Array([base + triangle.x, base + (triangle.y if front else triangle.z), base + (triangle.z if front else triangle.y)]))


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


## materials 非空時用它（surface 名稱 -> Material），否則向 look 要。
func mesh(look: LevelLook, materials: Dictionary = {}) -> ArrayMesh:
	var result: ArrayMesh = ArrayMesh.new()
	for surface_name: String in surfaces:
		var surface: Surface = surfaces[surface_name]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surface.vertices
		arrays[Mesh.ARRAY_NORMAL] = surface.normals
		arrays[Mesh.ARRAY_INDEX] = surface.indices
		if surface.uvs.size() == surface.vertices.size():
			arrays[Mesh.ARRAY_TEX_UV] = surface.uvs
		var index: int = result.get_surface_count()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_name(index, surface_name)
		result.surface_set_material(index, look.material(surface_name) if materials.is_empty() else materials[surface_name])
	return result
