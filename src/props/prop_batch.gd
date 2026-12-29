extends RefCounted
## 累積家具的幾何與碰撞盒，同一種 surface 併成一個網格，讓整個 chunk 只多兩個 draw call。
## 座標為「目前擺放點」的區域座標：正面朝 -Z，facing 每加 1 順時針轉 90 度。

const PropShapes: GDScript = preload("res://src/props/prop_shapes.gd")

## 視線高度約 1.65 m：高於此的頂面與低於此的底面永遠看不到，直接省略。
const EYE_LOW: float = 1.6
const EYE_HIGH: float = 1.75
## soft() 的倒角達到此值才做完整圓角
const FULL_ROUND: float = 0.04


class Surface:
	extends RefCounted
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()


## surface 名稱 -> Surface
var surfaces: Dictionary = {}
## chunk 座標的碰撞盒
var solids: Array[AABB] = []
## false 時只用方盒與最少的圓管：超過三角形預算的 chunk 由 PropBuilder 改用此模式。
var fine: bool = true
## true 時只算三角形數、不產生幾何，用來量預算
var counting: bool = false
var _counted: int = 0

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
	var at: Vector3 = _point(center)
	var shape: PropShapes.Shape = PropShapes.cube(at.y + size.y * 0.5 < EYE_HIGH, at.y - size.y * 0.5 > EYE_LOW)
	var basis: Basis = _basis()
	_add(surface, shape, Basis(basis.x * size.x, basis.y * size.y, basis.z * size.z), basis, at)


## 貼在表面上的單面薄片（抽屜縫、把手、螢幕），比 box 省三角形。side 為朝向的 z 方向（±1）。
func plate(center: Vector3, size: Vector2, side: int, surface: String = "trim") -> void:
	var normal: Vector3 = _turned(Vector3(0, 0, signf(side)))
	var right: Vector3 = Vector3.UP.cross(normal) * size.x * 0.5
	var up: Vector3 = Vector3.UP * size.y * 0.5
	var c: Vector3 = _point(center)
	_quad(_surface(surface), c - right - up, c + right - up, c + right + up, c - right + up, normal)


## 倒角的盒子。bevel 達 FULL_ROUND 的軟件（床墊、坐墊）每條稜都倒角，其餘只倒上緣。
func soft(center: Vector3, size: Vector3, surface: String = "prop", bevel: float = 0.015) -> void:
	var at: Vector3 = _point(center)
	var smallest: float = minf(size.x, minf(size.y, size.z))
	var rounded: bool = bevel >= FULL_ROUND
	var seen_top: bool = at.y + size.y * 0.5 < EYE_HIGH
	if not fine or smallest < 0.015 or not (rounded or seen_top):
		box(center, size, surface)
		return
	var cut: float = minf(bevel, smallest * 0.45)
	var shape: PropShapes.Shape = PropShapes.rounded_box(size, cut, seen_top, at.y - size.y * 0.5 > EYE_LOW) if rounded else PropShapes.topped_box(size, cut)
	var basis: Basis = _basis()
	_add(surface, shape, basis, basis, at)


## 圓柱（管線、鍋爐、桌腳），側面平滑著色。capped 時兩端封口。
func pipe(from: Vector3, to: Vector3, radius: float, sides: int = 6, surface: String = "trim", capped: bool = false) -> void:
	var a: Vector3 = _point(from)
	var b: Vector3 = _point(to)
	var frame: Basis = _frame((b - a).normalized())
	var profile: PackedVector2Array = PackedVector2Array([Vector2(1, 0), Vector2(1, 1)])
	if capped:
		profile = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var stretched: Basis = Basis(frame.x * radius, frame.y * a.distance_to(b), frame.z * radius)
	_add(surface, PropShapes.lathe(profile, sides), stretched, frame, a)


## 旋轉體。profile 為（半徑, 沿 axis 的距離），見 PropShapes.lathe。
func lathe(base: Vector3, profile: PackedVector2Array, sides: int, surface: String = "trim", axis: Vector3 = Vector3.UP) -> void:
	var frame: Basis = _frame(_turned(axis).normalized())
	_add(surface, PropShapes.lathe(profile, sides), frame, frame, _point(base))


## 套在管子上的法蘭或箍。
func ring(center: Vector3, axis: Vector3, radius: float, lip: float, width: float, sides: int, surface: String = "trim") -> void:
	var half: float = width * 0.5
	var outer: float = radius + lip
	lathe(center, PackedVector2Array([Vector2(radius, -half), Vector2(outer, -half), Vector2(outer, half), Vector2(radius, half)]), sides, surface, axis)


## 圓環（轉輪、把手），axis 為圓面的法線。
func torus(center: Vector3, axis: Vector3, major: float, minor: float, segments: int, sides: int, surface: String = "trim") -> void:
	var frame: Basis = _frame(_turned(axis).normalized())
	_add(surface, PropShapes.torus(major, minor, segments, sides), frame, frame, _point(center))


## 打褶的布幕，正面朝區域座標的 +Z。
func pleats(center: Vector3, size: Vector2, surface: String = "prop") -> void:
	var basis: Basis = _basis()
	_add(surface, PropShapes.pleats(size.x, size.y, 0.14, 0.033), basis, basis, _point(center))


## 兩點之間的雙面打褶布（屏風的一扇）。from、to 是下緣兩端，可以是任意水平方向。
func folded_panel(from: Vector3, to: Vector3, height: float, surface: String = "prop") -> void:
	var a: Vector3 = _point(from)
	var b: Vector3 = _point(to)
	var right: Vector3 = (b - a).normalized()
	# 寬度取整到公分，幾何快取才不會隨房間無限增加
	var shape: PropShapes.Shape = PropShapes.pleats(snappedf(a.distance_to(b), 0.01), height, 0.14, 0.012)
	var center: Vector3 = (a + b) * 0.5 + Vector3.UP * height * 0.5
	for side: float in [1.0, -1.0]:
		var basis: Basis = Basis(right * side, Vector3.UP, right.cross(Vector3.UP) * side)
		_add(surface, shape, basis, basis, center)


## 鋪桌巾的圓桌，base 為地面上的圓心。
func drape(base: Vector3, radius: float, height: float, surface: String = "prop") -> void:
	var basis: Basis = _basis()
	_add(surface, PropShapes.drape(radius, height, 10), basis, basis, _point(base))


## 記下目前的長度，rewind() 可退回到這裡。
func mark() -> Dictionary:
	var sizes: Dictionary = {}
	for surface: String in surfaces:
		sizes[surface] = Vector2i(surfaces[surface].vertices.size(), surfaces[surface].indices.size())
	return {"surfaces": sizes, "solids": solids.size()}


func rewind(to: Dictionary) -> void:
	var sizes: Dictionary = to["surfaces"]
	for surface: String in surfaces.keys():
		if not sizes.has(surface):
			surfaces.erase(surface)
			continue
		var target: Surface = surfaces[surface]
		target.vertices.resize(sizes[surface].x)
		target.normals.resize(sizes[surface].x)
		target.indices.resize(sizes[surface].y)
	solids.resize(to["solids"])


func solid(center: Vector3, size: Vector3) -> void:
	var turned: Vector3 = _turned_size(size)
	solids.append(AABB(_point(center) - turned * 0.5, turned))


func triangle_count() -> int:
	var count: int = 0
	for target: Surface in surfaces.values():
		count += target.indices.size()
	return _counted + count / 3


func _turned(v: Vector3) -> Vector3:
	match _facing:
		1:
			return Vector3(-v.z, v.y, v.x)
		2:
			return Vector3(-v.x, v.y, -v.z)
		3:
			return Vector3(v.z, v.y, -v.x)
	return v


## 與 _turned 相同的轉向
func _basis() -> Basis:
	return Basis(_turned(Vector3.RIGHT), Vector3.UP, _turned(Vector3.BACK))


## 以 axis 為 Y 軸的右手座標系
static func _frame(axis: Vector3) -> Basis:
	var side: Vector3 = axis.cross(Vector3.RIGHT if absf(axis.y) > 0.99 else Vector3.UP).normalized()
	return Basis(side, axis, side.cross(axis))


## 頂點與法線用引擎的整批轉換，比逐點 append 快得多。
func _add(surface: String, shape: PropShapes.Shape, basis: Basis, normal_basis: Basis, origin: Vector3) -> void:
	if counting:
		_counted += shape.indices.size() / 3
		return
	var target: Surface = _surface(surface)
	var base: int = target.vertices.size()
	target.vertices.append_array(Transform3D(basis, origin) * shape.vertices)
	target.normals.append_array(Transform3D(normal_basis, Vector3.ZERO) * shape.normals)
	# 透過物件屬性做下標賦值會整個陣列複製一次，逐項 append 才是原地修改
	for index: int in shape.indices:
		target.indices.append(base + index)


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
	if counting:
		_counted += 2
		return
	# 逐項 append 比陣列常值快很多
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
