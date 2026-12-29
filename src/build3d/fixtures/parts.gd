extends RefCounted
## 固定物共用的幾何零件，都寫進 ChunkMesher。


static func face(mesher: ChunkMesher, surface: String, corners: Array, normal: Vector3, uvs: Array = []) -> void:
	var uv: PackedVector2Array = PackedVector2Array(uvs)
	if uv.is_empty():
		uv.resize(4)
	mesher.patch(surface, PackedVector3Array(corners), PackedVector3Array([normal, normal, normal, normal]), uv)


## 軸向方塊的頂面與四個側面；底面貼地或看不到。
static func block(mesher: ChunkMesher, surface: String, bounds: AABB, top: String = "") -> void:
	var a: Vector3 = bounds.position
	var b: Vector3 = bounds.end
	face(mesher, surface if top.is_empty() else top, [Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)], Vector3.UP)
	face(mesher, surface, [Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z)], Vector3.BACK)
	face(mesher, surface, [Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z)], Vector3.FORWARD)
	face(mesher, surface, [Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z)], Vector3.RIGHT)
	face(mesher, surface, [Vector3(a.x, b.y, a.z), Vector3(a.x, b.y, b.z), Vector3(a.x, a.y, b.z), Vector3(a.x, a.y, a.z)], Vector3.LEFT)


## 沿 path 的圓管。axes 是每個點上與管軸垂直的參考方向；along 寫進 UV.x，沒給就用 0。
static func tube(mesher: ChunkMesher, surface: String, path: PackedVector3Array, axes: PackedVector3Array, radius: float, sides: int, inward: bool = false, along: PackedFloat32Array = PackedFloat32Array()) -> void:
	var rings: Array[PackedVector3Array] = []
	for i: int in path.size():
		var tangent: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var a: Vector3 = (axes[i] - tangent * tangent.dot(axes[i])).normalized()
		var b: Vector3 = tangent.cross(a)
		var ring: PackedVector3Array = PackedVector3Array()
		for s: int in sides:
			var angle: float = TAU * s / sides
			ring.append(a * cos(angle) + b * sin(angle))
		rings.append(ring)
	var flip: float = -1.0 if inward else 1.0
	for i: int in path.size() - 1:
		var u: Vector2 = Vector2.ZERO if along.is_empty() else Vector2(along[i], along[i + 1])
		for s: int in sides:
			var next: int = (s + 1) % sides
			var normals: PackedVector3Array = PackedVector3Array([rings[i][s], rings[i][next], rings[i + 1][next], rings[i + 1][s]])
			var corners: PackedVector3Array = PackedVector3Array([
				path[i] + normals[0] * radius, path[i] + normals[1] * radius,
				path[i + 1] + normals[2] * radius, path[i + 1] + normals[3] * radius])
			for k: int in 4:
				normals[k] *= flip
			mesher.patch(surface, corners, normals, PackedVector2Array([Vector2(u.x, 0), Vector2(u.x, 0), Vector2(u.y, 0), Vector2(u.y, 0)]))


## 粗細均勻的直管或折管（扶手、支柱）。
static func pipe(mesher: ChunkMesher, surface: String, path: PackedVector3Array, side: Vector3, radius: float, sides: int = 8) -> void:
	var axes: PackedVector3Array = PackedVector3Array()
	for i: int in path.size():
		axes.append(side)
	tube(mesher, surface, path, axes, radius, sides)


## 平面圓環。UV.x 在內緣為 0、外緣為 1；inner 為 0 時是圓盤。
static func ring(mesher: ChunkMesher, surface: String, center: Vector3, normal: Vector3, inner: float, outer: float, segments: int) -> void:
	var a: Vector3 = normal.cross(Vector3.FORWARD if absf(normal.z) < 0.9 else Vector3.RIGHT).normalized()
	var b: Vector3 = normal.cross(a)
	for s: int in segments:
		var from: Vector3 = a * cos(TAU * s / segments) + b * sin(TAU * s / segments)
		var to: Vector3 = a * cos(TAU * (s + 1) / segments) + b * sin(TAU * (s + 1) / segments)
		face(mesher, surface, [center + from * inner, center + from * outer, center + to * outer, center + to * inner], normal, [Vector2.ZERO, Vector2.RIGHT, Vector2.RIGHT, Vector2.ZERO])
