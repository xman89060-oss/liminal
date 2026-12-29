extends RefCounted
## 從天花板伸出、沒有起點的水道滑梯：直直穿出天花板，彎成一圈多的螺旋，停在水面上方。
## 管子裡越深越黑，看不到它從哪裡來。

const Fixture: GDScript = preload("res://src/build3d/fixtures/fixture.gd")
const Parts: GDScript = preload("res://src/build3d/fixtures/parts.gd")

const INNER: float = 0.6
const OUTER: float = 0.67
const SIDES: int = 14
## 穿出天花板的直管上下端（相對於天花板高度）
const STUB_ABOVE: float = 0.6
const STUB_BELOW: float = 0.6
const ELBOW: float = 1.5
const ELBOW_STEPS: int = 7
const HELIX_STEPS: int = 56
const TURNS: float = 1.25
## 出口管心高度
const MOUTH_HEIGHT: float = 1.45
const EXIT_LENGTH: float = 1.2
const FLANGE_SPACING: float = 3.0
const POST_SPACING: float = 6.5
const POST_RADIUS: float = 0.08
## 管底低於這個高度的段落要擋住玩家
const BLOCK_BELOW: float = 2.0
const BLOCK_PIECE: float = 0.45


class Path:
	extends RefCounted
	var points: PackedVector3Array = PackedVector3Array()
	## 每個點的徑向，當作圓管截面的參考軸
	var axes: PackedVector3Array = PackedVector3Array()
	## 從入口沿管子走的距離
	var lengths: PackedFloat32Array = PackedFloat32Array()

	func add(point: Vector3, axis: Vector3) -> void:
		lengths.append(0.0 if points.is_empty() else lengths[-1] + points[-1].distance_to(point))
		points.append(point)
		axes.append(axis)

	## 距入口 distance 公尺處的 {point, tangent, axis}
	func sample(distance: float) -> Dictionary:
		var i: int = 0
		while i < points.size() - 2 and lengths[i + 1] < distance:
			i += 1
		var t: float = clampf((distance - lengths[i]) / maxf(lengths[i + 1] - lengths[i], 0.0001), 0.0, 1.0)
		return {"point": points[i].lerp(points[i + 1], t), "tangent": (points[i + 1] - points[i]).normalized(), "axis": axes[i]}


static func path(room: ChunkPlan.PlacedRoom, level: Dictionary) -> Path:
	var cell: float = level["cell_size"]
	var ceiling: float = WallBoxes.room_height(room, level)
	var middle: Vector2 = (Vector2(room.rect.position) + Vector2(room.rect.size) / 2.0) * cell
	var radius: float = float(room.template.get("params", {}).get("radius", 5.0))
	var random: RandomNumberGenerator = MapRandom.rng([room.seed, "fixture"])
	# 30 度加直角倍數：穿出天花板的位置剛好避開燈格
	var start: float = PI / 6.0 + random.randi_range(0, 3) * PI / 2.0
	var out: Path = Path.new()
	var place: Callable = func(angle: float, y: float) -> void:
		var axis: Vector3 = Vector3(cos(angle), 0, sin(angle))
		out.add(Vector3(middle.x, y, middle.y) + axis * radius, axis)
	place.call(start, ceiling + STUB_ABOVE)
	place.call(start, ceiling)
	var bend: float = ceiling - STUB_BELOW
	for i: int in ELBOW_STEPS + 1:
		var a: float = PI / 2.0 * i / ELBOW_STEPS
		place.call(start + ELBOW / radius * (1.0 - cos(a)), bend - ELBOW * sin(a))
	var from: float = start + ELBOW / radius
	var high: float = bend - ELBOW
	for i: int in range(1, HELIX_STEPS + 1):
		var t: float = float(i) / HELIX_STEPS
		place.call(from + TURNS * TAU * t, lerpf(high, MOUTH_HEIGHT, smoothstep(0.0, 1.0, t)))
	var axis: Vector3 = out.axes[-1]
	var forward: Vector3 = Vector3(-axis.z, 0, axis.x)
	out.add(out.points[-1] + forward * EXIT_LENGTH, axis)
	return out


static func shape(fixture: Fixture, room: ChunkPlan.PlacedRoom, level: Dictionary) -> void:
	var line: Path = path(room, level)
	var total: float = line.lengths[-1]
	var pieces: int = ceili(total / BLOCK_PIECE)
	for i: int in pieces:
		# 斜的長段用一個方塊包住會大出很多，所以切短
		var a: Vector3 = line.sample(total * i / pieces)["point"]
		var b: Vector3 = line.sample(total * (i + 1) / pieces)["point"]
		if minf(a.y, b.y) - OUTER >= BLOCK_BELOW:
			continue
		var bounds: AABB = AABB(a, Vector3.ZERO).expand(b).grow(OUTER * 0.8)
		fixture.boxes.append(bounds)
		fixture.footprints.append(bounds)
	for foot: Vector3 in posts(line):
		var post: AABB = AABB(Vector3(foot.x - POST_RADIUS, 0, foot.z - POST_RADIUS), Vector3(POST_RADIUS * 2, foot.y, POST_RADIUS * 2))
		fixture.boxes.append(post)
		fixture.footprints.append(post)


## 支柱頂端（管底）的位置。
static func posts(line: Path) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var distance: float = POST_SPACING
	while distance < line.lengths[-1]:
		var at: Vector3 = line.sample(distance)["point"]
		if at.y - OUTER > 1.8 and not _crosses(line, at):
			out.append(at - Vector3.UP * OUTER)
		distance += POST_SPACING
	return out


## 螺旋上下兩圈重疊處，從上圈立柱子會穿過下圈。
static func _crosses(line: Path, at: Vector3) -> bool:
	for point: Vector3 in line.points:
		if point.y < at.y - OUTER * 2.0 and Vector2(point.x - at.x, point.z - at.z).length() < OUTER + POST_RADIUS + 0.2:
			return true
	return false


static func draw(mesher: ChunkMesher, room: ChunkPlan.PlacedRoom, level: Dictionary) -> void:
	var line: Path = path(room, level)
	var total: float = line.lengths[-1]
	var from_mouth: PackedFloat32Array = PackedFloat32Array()
	for length: float in line.lengths:
		from_mouth.append(total - length)
	Parts.tube(mesher, "slide", line.points, line.axes, OUTER, SIDES)
	Parts.tube(mesher, "inside", line.points, line.axes, INNER, SIDES, true, from_mouth)

	# 一節一節用法蘭接起來
	var distance: float = FLANGE_SPACING
	while distance < total - 0.5:
		var at: Dictionary = line.sample(distance)
		_flange(mesher, at["point"], at["tangent"], at["axis"], 0.07)
		distance += FLANGE_SPACING

	var mouth: Vector3 = line.points[-1]
	var forward: Vector3 = (mouth - line.points[-2]).normalized()
	_flange(mesher, mouth - forward * 0.07, forward, line.axes[-1], 0.07)
	Parts.ring(mesher, "slide", mouth, forward, INNER, OUTER + 0.06, SIDES * 2)

	for top: Vector3 in posts(line):
		var foot: Vector3 = Vector3(top.x, 0, top.z)
		Parts.pipe(mesher, "steel", PackedVector3Array([foot, top + Vector3.UP * 0.03]), Vector3.RIGHT, POST_RADIUS, 10)
		Parts.ring(mesher, "steel", foot + Vector3.UP * 0.015, Vector3.UP, POST_RADIUS, 0.22, 12)

	_trickle(mesher, mouth - Vector3.UP * INNER, forward, float(room.template.get("water", 0.0)))


static func _flange(mesher: ChunkMesher, at: Vector3, tangent: Vector3, axis: Vector3, half: float) -> void:
	var line: PackedVector3Array = PackedVector3Array([at - tangent * half, at + tangent * half])
	Parts.tube(mesher, "slide", line, PackedVector3Array([axis, axis]), OUTER + 0.06, SIDES)
	for end: float in [-1.0, 1.0]:
		Parts.ring(mesher, "slide", at + tangent * half * end, tangent * end, OUTER, OUTER + 0.06, SIDES)


## 出口垂下的一道薄水流。
static func _trickle(mesher: ChunkMesher, lip: Vector3, forward: Vector3, water: float) -> void:
	var side: Vector3 = forward.cross(Vector3.UP).normalized()
	var drop: float = maxf(lip.y - water, 0.05)
	var steps: int = 5
	for i: int in steps:
		var points: Array = []
		for t: float in [float(i) / steps, float(i + 1) / steps]:
			var at: Vector3 = lip + forward * 0.35 * t - Vector3.UP * drop * t * t
			var width: float = lerpf(0.22, 0.12, t)
			points.append(at - side * width)
			points.append(at + side * width)
		Parts.face(mesher, "water", [points[0], points[1], points[3], points[2]], forward)
