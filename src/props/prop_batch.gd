extends RefCounted
## 累積家具的幾何與碰撞盒，同一種 surface 併成一個網格，讓整個 chunk 只多兩個 draw call。
## 座標為「目前擺放點」的區域座標：正面朝 -Z，facing 每加 1 順時針轉 90 度。

## 視線高度約 1.65 m：高於此的頂面與低於此的底面永遠看不到，直接省略。
const EYE_LOW: float = 1.6
const EYE_HIGH: float = 1.75


class Surface:
	extends RefCounted
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()


## surface 名稱 -> Surface
var surfaces: Dictionary = {}
## chunk 座標的碰撞盒
var solids: Array[AABB] = []

var _origin: Vector3 = Vector3.ZERO
var _facing: int = 0
var _stack: Array = []


## 設定擺放點（chunk 座標），並清掉先前的 push。
func place(origin: Vector3, facing: int = 0) -> void:
	_origin = origin
	_facing = posmod(facing, 4)
	_stack.clear()


## 在目前座標系中再偏移、轉向，用完以 pop() 復原。
func push(offset: Vector3, turn: int = 0) -> void:
	_stack.append([_origin, _facing])
	_origin = _point(offset)
	_facing = posmod(_facing + turn, 4)


func pop() -> void:
	var held: Array = _stack.pop_back()
	_origin = held[0]
	_facing = held[1]


func box(center: Vector3, size: Vector3, surface: String = "prop") -> void:
	var half: Vector3 = _turned_size(size) * 0.5
	var a: Vector3 = _point(center) - half
	var b: Vector3 = _point(center) + half
	var target: Surface = _surface(surface)
	if b.y < EYE_HIGH:
		_quad(target, Vector3(a.x, b.y, a.z), Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3.UP)
	if a.y > EYE_LOW:
		_quad(target, Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z), Vector3.DOWN)
	_quad(target, Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3.RIGHT)
	_quad(target, Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(a.x, b.y, a.z), Vector3.LEFT)
	_quad(target, Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z), Vector3.BACK)
	_quad(target, Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3.FORWARD)


## 貼在表面上的單面薄片（抽屜縫、把手、螢幕），比 box 省三角形。side 為朝向的 z 方向（±1）。
func plate(center: Vector3, size: Vector2, side: int, surface: String = "trim") -> void:
	var normal: Vector3 = _turned(Vector3(0, 0, signf(side)))
	var right: Vector3 = Vector3.UP.cross(normal) * size.x * 0.5
	var up: Vector3 = Vector3.UP * size.y * 0.5
	var c: Vector3 = _point(center)
	_quad(_surface(surface), c - right - up, c + right - up, c + right + up, c - right + up, normal)


## 低面數圓柱（管線、鍋爐、桌腳）。capped 時兩端封口。
func pipe(from: Vector3, to: Vector3, radius: float, sides: int = 6, surface: String = "trim", capped: bool = false) -> void:
	var a: Vector3 = _point(from)
	var b: Vector3 = _point(to)
	var axis: Vector3 = (b - a).normalized()
	var side: Vector3 = axis.cross(Vector3.RIGHT if absf(axis.y) > 0.99 else Vector3.UP).normalized()
	var other: Vector3 = axis.cross(side)
	var ring: PackedVector3Array = PackedVector3Array()
	for i: int in sides:
		var angle: float = TAU * i / sides
		ring.append((side * cos(angle) + other * sin(angle)) * radius)
	var target: Surface = _surface(surface)
	for i: int in sides:
		var p: Vector3 = ring[i]
		var q: Vector3 = ring[(i + 1) % sides]
		_quad(target, a + p, a + q, b + q, b + p, (p + q).normalized())
	if capped:
		for i: int in range(1, sides - 1):
			_triangle(target, b + ring[0], b + ring[i], b + ring[i + 1], axis)
			_triangle(target, a + ring[0], a + ring[i + 1], a + ring[i], -axis)


func solid(center: Vector3, size: Vector3) -> void:
	var turned: Vector3 = _turned_size(size)
	solids.append(AABB(_point(center) - turned * 0.5, turned))


func triangle_count() -> int:
	var count: int = 0
	for target: Surface in surfaces.values():
		count += target.indices.size()
	return count / 3


func _turned(v: Vector3) -> Vector3:
	match _facing:
		1:
			return Vector3(-v.z, v.y, v.x)
		2:
			return Vector3(-v.x, v.y, -v.z)
		3:
			return Vector3(v.z, v.y, -v.x)
	return v


func _turned_size(size: Vector3) -> Vector3:
	return size if _facing % 2 == 0 else Vector3(size.z, size.y, size.x)


func _point(local: Vector3) -> Vector3:
	return _origin + _turned(local)


func _surface(surface: String) -> Surface:
	if not surfaces.has(surface):
		surfaces[surface] = Surface.new()
	return surfaces[surface]


## 四點由外側看為逆時針；Godot 的正面是順時針，所以索引反向。
func _quad(target: Surface, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3) -> void:
	# 這是整個 chunk 最熱的地方，逐項 append 比陣列常值快很多
	var base: int = target.vertices.size()
	target.vertices.append(p0)
	target.vertices.append(p1)
	target.vertices.append(p2)
	target.vertices.append(p3)
	for i: int in 4:
		target.normals.append(normal)
	target.indices.append(base)
	target.indices.append(base + 2)
	target.indices.append(base + 1)
	target.indices.append(base)
	target.indices.append(base + 3)
	target.indices.append(base + 2)


func _triangle(target: Surface, p0: Vector3, p1: Vector3, p2: Vector3, normal: Vector3) -> void:
	var base: int = target.vertices.size()
	for point: Vector3 in [p0, p1, p2]:
		target.vertices.append(point)
		target.normals.append(normal)
	for index: int in [0, 2, 1]:
		target.indices.append(base + index)
