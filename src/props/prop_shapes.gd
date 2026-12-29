extends RefCounted
## 家具用的幾何模板：圓角盒、旋轉體、圓環、布簾。每種尺寸只算一次，擺放時整批轉換。

## 相鄰兩段輪廓的法線夾角小於此值就平滑著色，否則保留稜線
const CREASE: float = deg_to_rad(50.0)


class Shape:
	extends RefCounted
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()

	func point(vertex: Vector3, normal: Vector3) -> int:
		vertices.append(vertex)
		normals.append(normal)
		return vertices.size() - 1

	## 自動選繞向，讓正面朝法線（Godot 以順時針為正面）。面積為零的三角形略過。
	func triangle(a: int, b: int, c: int) -> void:
		var face: Vector3 = (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		if face.length_squared() < 1e-12:
			return
		var outward: bool = face.dot(normals[a] + normals[b] + normals[c]) > 0.0
		indices.append(a)
		indices.append(b if outward else c)
		indices.append(c if outward else b)

	func quad(a: int, b: int, c: int, d: int) -> void:
		triangle(a, b, c)
		triangle(a, c, d)


static var _cache: Dictionary = {}


## 邊長 1 的方盒，擺放時用縮放成任意尺寸。看不到的頂面與底面省略。
static func cube(top: bool, bottom: bool) -> Shape:
	var key: int = int(top) + int(bottom) * 2
	if _cache.has(key):
		return _cache[key]
	var made: Shape = Shape.new()
	for axis: int in 3:
		for side: float in [-0.5, 0.5]:
			if axis == 1 and not (top if side > 0.0 else bottom):
				continue
			var normal: Vector3 = Vector3.ZERO
			normal[axis] = side * 2.0
			var base: int = made.vertices.size()
			for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
				var at: Vector3 = Vector3.ZERO
				at[axis] = side
				at[(axis + 1) % 3] = corner.x
				at[(axis + 2) % 3] = corner.y
				made.point(at, normal)
			made.quad(base, base + 1, base + 2, base + 3)
	_cache[key] = made
	return made


## 稜邊倒角的盒子，中心在原點。面上的頂點沿用面的法線，倒角因此看起來是圓的。
## top／bottom 為 false 時省略該面與它的倒角，側面直接延伸到底，不會露出縫。
static func rounded_box(size: Vector3, bevel: float, top: bool, bottom: bool) -> Shape:
	var key: Array = ["box", size, bevel, top, bottom]
	if _cache.has(key):
		return _cache[key]
	var made: Shape = Shape.new()
	var half: Vector3 = size * 0.5
	var inner: Vector3 = half - Vector3.ONE * bevel
	# 角落編號的三個位元分別代表 x、y、z 的正向
	var on_x: PackedInt32Array = PackedInt32Array()
	var on_y: PackedInt32Array = PackedInt32Array()
	var on_z: PackedInt32Array = PackedInt32Array()
	for corner: int in 8:
		var s: Vector3 = Vector3(1 if corner & 1 else -1, 1 if corner & 2 else -1, 1 if corner & 4 else -1)
		var kept: bool = top if s.y > 0.0 else bottom
		var y: float = inner.y if kept else half.y
		on_x.append(made.point(Vector3(s.x * half.x, s.y * y, s.z * inner.z), Vector3(s.x, 0, 0)))
		on_y.append(made.point(Vector3(s.x * inner.x, s.y * half.y, s.z * inner.z), Vector3(0, s.y, 0)) if kept else -1)
		on_z.append(made.point(Vector3(s.x * inner.x, s.y * y, s.z * half.z), Vector3(0, 0, s.z)))
	for x: int in [0, 1]:
		made.quad(on_x[x], on_x[x + 2], on_x[x + 6], on_x[x + 4])
	for z: int in [0, 4]:
		made.quad(on_z[z], on_z[z + 1], on_z[z + 3], on_z[z + 2])
		for x: int in [0, 1]:
			made.quad(on_x[z + x], on_x[z + x + 2], on_z[z + x + 2], on_z[z + x])
	for y: int in [0, 2]:
		if not (top if y > 0 else bottom):
			continue
		made.quad(on_y[y], on_y[y + 1], on_y[y + 5], on_y[y + 4])
		for z: int in [0, 4]:
			made.quad(on_y[y + z], on_y[y + z + 1], on_z[y + z + 1], on_z[y + z])
		for x: int in [0, 1]:
			made.quad(on_x[x + y], on_x[x + y + 4], on_y[x + y + 4], on_y[x + y])
		for z: int in [0, 4]:
			for x: int in [0, 1]:
				made.triangle(on_x[x + y + z], on_y[x + y + z], on_z[x + y + z])
	_cache[key] = made
	return made


## 只倒上緣的盒子：三角形約為方盒的兩倍，給桌面、座面、層板這類薄件。
static func topped_box(size: Vector3, bevel: float) -> Shape:
	var key: Array = ["top", size, bevel]
	if _cache.has(key):
		return _cache[key]
	var made: Shape = Shape.new()
	var half: Vector3 = size * 0.5
	var lip: float = half.y - bevel
	var ring: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var top: PackedInt32Array = PackedInt32Array()
	for corner: Vector2 in ring:
		top.append(made.point(Vector3(corner.x * (half.x - bevel), half.y, corner.y * (half.z - bevel)), Vector3.UP))
	made.quad(top[0], top[1], top[2], top[3])
	for i: int in 4:
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % 4]
		var out: Vector3 = Vector3(a.x + b.x, 0, a.y + b.y).normalized()
		var low_a: int = made.point(Vector3(a.x * half.x, -half.y, a.y * half.z), out)
		var low_b: int = made.point(Vector3(b.x * half.x, -half.y, b.y * half.z), out)
		var high_a: int = made.point(Vector3(a.x * half.x, lip, a.y * half.z), out)
		var high_b: int = made.point(Vector3(b.x * half.x, lip, b.y * half.z), out)
		made.quad(low_a, low_b, high_b, high_a)
		made.quad(high_a, high_b, top[(i + 1) % 4], top[i])
	_cache[key] = made
	return made


## 繞 Y 軸的旋轉體。profile 的每一點為（半徑, 高度），由下往上排時正面朝外；
## 從軸心出發再回到軸心即為封閉實體。
static func lathe(profile: PackedVector2Array, sides: int) -> Shape:
	var key: Array = ["lathe", profile, sides]
	if _cache.has(key):
		return _cache[key]
	var made: Shape = Shape.new()
	var flat: PackedVector2Array = PackedVector2Array()
	for i: int in profile.size() - 1:
		var step: Vector2 = profile[i + 1] - profile[i]
		flat.append(Vector2(step.y, -step.x).normalized())
	for i: int in flat.size():
		var from: Vector2 = _blend(flat[i], flat[i - 1] if i > 0 else flat[i])
		var to: Vector2 = _blend(flat[i], flat[i + 1] if i < flat.size() - 1 else flat[i])
		var base: int = made.vertices.size()
		for side: int in sides:
			var out: Vector3 = Vector3(cos(TAU * side / sides), 0, sin(TAU * side / sides))
			made.point(out * profile[i].x + Vector3(0, profile[i].y, 0), Vector3(out.x * from.x, from.y, out.z * from.x))
			made.point(out * profile[i + 1].x + Vector3(0, profile[i + 1].y, 0), Vector3(out.x * to.x, to.y, out.z * to.x))
		for side: int in sides:
			var a: int = base + side * 2
			var b: int = base + ((side + 1) % sides) * 2
			made.quad(a, b, b + 1, a + 1)
	_cache[key] = made
	return made


static func _blend(own: Vector2, other: Vector2) -> Vector2:
	return (own + other).normalized() if absf(own.angle_to(other)) < CREASE else own


## 在 XZ 平面的圓環（軸為 Y），arc 小於一圈時為彎管：由 +X 轉向 +Z。
static func torus(major: float, minor: float, segments: int, sides: int, arc: float = TAU) -> Shape:
	var key: Array = ["torus", major, minor, segments, sides, arc]
	if _cache.has(key):
		return _cache[key]
	var made: Shape = Shape.new()
	for i: int in segments + 1:
		var out: Vector3 = Vector3(cos(arc * i / segments), 0, sin(arc * i / segments))
		for side: int in sides:
			var normal: Vector3 = out * cos(TAU * side / sides) + Vector3.UP * sin(TAU * side / sides)
			made.point(out * major + normal * minor, normal)
	for i: int in segments:
		for side: int in sides:
			var a: int = i * sides + side
			var b: int = i * sides + (side + 1) % sides
			made.quad(a, b, b + sides, a + sides)
	_cache[key] = made
	return made


## 打褶的布幕：寬沿 X、高沿 Y，只有朝 +Z 的一面。褶子用平面法線，明暗才分得出來。
static func pleats(width: float, height: float, fold: float, depth: float) -> Shape:
	var key: Array = ["pleats", width, height, fold, depth]
	if _cache.has(key):
		return _cache[key]
	var made: Shape = Shape.new()
	var count: int = maxi(2, roundi(width / fold))
	var half: float = height * 0.5
	for i: int in count:
		var a: Vector3 = Vector3(-width * 0.5 + width * i / count, 0, depth if i % 2 == 0 else -depth)
		var b: Vector3 = Vector3(-width * 0.5 + width * (i + 1) / count, 0, -a.z)
		var normal: Vector3 = Vector3(a.z - b.z, 0, b.x - a.x).normalized()
		var base: int = made.vertices.size()
		for corner: Vector3 in [a - Vector3(0, half, 0), b - Vector3(0, half, 0), b + Vector3(0, half, 0), a + Vector3(0, half, 0)]:
			made.point(corner, normal)
		made.quad(base, base + 1, base + 2, base + 3)
	_cache[key] = made
	return made


## 圓桌的桌巾：桌面半徑 radius、由地面附近垂到 height，下襬一褶一褶向外。
static func drape(radius: float, height: float, folds: int) -> Shape:
	var key: Array = ["drape", radius, height, folds]
	if _cache.has(key):
		return _cache[key]
	var made: Shape = Shape.new()
	var count: int = folds * 2
	for i: int in count:
		var out: Vector3 = Vector3(cos(TAU * i / count), 0, sin(TAU * i / count))
		var hem: float = radius * (1.12 if i % 2 == 0 else 0.99)
		var normal: Vector3 = (out + Vector3(-out.z, 0, out.x) * (0.0 if i % 2 == 0 else 0.3)).normalized()
		made.point(out * hem + Vector3(0, 0.03, 0), normal)
		made.point(out * radius + Vector3(0, height - 0.03, 0), normal)
	# 桌緣圓角與桌面
	var rim: int = made.vertices.size()
	for i: int in count:
		var out: Vector3 = Vector3(cos(TAU * i / count), 0, sin(TAU * i / count))
		made.point(out * radius + Vector3(0, height - 0.03, 0), out)
		made.point(out * (radius - 0.03) + Vector3(0, height, 0), Vector3.UP)
	var middle: int = made.point(Vector3(0, height, 0), Vector3.UP)
	for i: int in count:
		var next: int = (i + 1) % count
		made.quad(i * 2, next * 2, next * 2 + 1, i * 2 + 1)
		made.quad(rim + i * 2, rim + next * 2, rim + next * 2 + 1, rim + i * 2 + 1)
		made.triangle(rim + i * 2 + 1, rim + next * 2 + 1, middle)
	_cache[key] = made
	return made
