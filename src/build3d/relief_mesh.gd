extends RefCounted
## 房間高低差的網格與碰撞（docs/vertical.md「高低差」）。高度一律來自 RoomRelief，座標為 chunk 本地公尺。
## 碰撞照 RoomRelief 的平面與斜坡；`steps: true` 的坡道只有外觀畫成階梯，斜坡穿過每階踏面中點。

## 階梯一階的高度上限
const STEP_RISE: float = 0.17
## 落差邊緣的收邊條：頂面寬、側面高；落差小於這個值不加
const LIP_WIDTH: float = 0.05
const LIP_HEIGHT: float = 0.035
const LIP_MIN_DROP: float = 0.1
## 收邊條離表面的距離，避免 z-fighting
const LIFT: float = 0.004
const EPSILON: float = 0.001
const FLAT: Dictionary = {"from": 0.0, "to": 0.0}


class Room:
	extends RefCounted
	var bounds: Rect2
	## 碰撞用：RoomRelief 的原始片段
	var solid: Array[Dictionary] = []
	## 外觀用：要畫成階梯的坡面已切成一階一階的平面
	var shown: Array[Dictionary] = []


class Ground:
	extends RefCounted
	var rooms: Array[Room] = []
	## 最深的下沉深度（正值），沒有下沉區時為 0
	var deepest: float = 0.0

	## 扣掉所有高低差片段後，仍在層地板高度的矩形。
	func floor_rects(side: float) -> Array[Rect2]:
		var out: Array[Rect2] = [Rect2(0, 0, side, side)]
		for room: Room in rooms:
			for piece: Dictionary in room.solid:
				out = _subtract(out, piece["rect"])
		return out

	## 平面片段的實心柱，底在 -thickness。
	func boxes(thickness: float) -> Array[AABB]:
		var out: Array[AABB] = []
		for room: Room in rooms:
			for piece: Dictionary in room.solid:
				if piece["from"] != piece["to"]:
					continue
				var rect: Rect2 = piece["rect"]
				out.append(AABB(Vector3(rect.position.x, -thickness, rect.position.y), Vector3(rect.size.x, float(piece["to"]) + thickness, rect.size.y)))
		return out

	## 坡面片段的楔形體，底在 -thickness。
	func hulls(thickness: float) -> Array[PackedVector3Array]:
		var out: Array[PackedVector3Array] = []
		for room: Room in rooms:
			for piece: Dictionary in room.solid:
				if piece["from"] == piece["to"]:
					continue
				var points: PackedVector3Array = PackedVector3Array()
				for at: Vector2 in corners(piece["rect"]):
					points.append(Vector3(at.x, RoomRelief.sample(piece, at), at.y))
					points.append(Vector3(at.x, -thickness, at.y))
				out.append(points)
		return out

	## 依序繞一圈的四個角。
	static func corners(rect: Rect2) -> Array[Vector2]:
		return [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]

	static func _subtract(rects: Array[Rect2], hole: Rect2) -> Array[Rect2]:
		var out: Array[Rect2] = []
		for rect: Rect2 in rects:
			var cut: Rect2 = rect.intersection(hole)
			if cut.size.x <= EPSILON or cut.size.y <= EPSILON:
				out.append(rect)
				continue
			for part: Rect2 in [
				Rect2(rect.position.x, rect.position.y, rect.size.x, cut.position.y - rect.position.y),
				Rect2(rect.position.x, cut.end.y, rect.size.x, rect.end.y - cut.end.y),
				Rect2(rect.position.x, cut.position.y, cut.position.x - rect.position.x, cut.size.y),
				Rect2(cut.end.x, cut.position.y, rect.end.x - cut.end.x, cut.size.y),
			]:
				if part.size.x > EPSILON and part.size.y > EPSILON:
					out.append(part)
		return out


static func collect(plan: ChunkPlan, level: Dictionary) -> Ground:
	var ground: Ground = Ground.new()
	var cell: float = level["cell_size"]
	for placed: ChunkPlan.PlacedRoom in plan.rooms:
		var features: Array = placed.template.get("relief", [])
		if features.is_empty():
			continue
		var room: Room = Room.new()
		room.bounds = Rect2(Vector2(placed.rect.position) * cell, Vector2(placed.rect.size) * cell)
		for feature: Dictionary in features:
			for piece: Dictionary in RoomRelief.feature_pieces(feature, placed, cell):
				room.solid.append(piece)
				if feature.get("steps", false) and piece["from"] != piece["to"]:
					room.shown.append_array(stairs(piece))
				else:
					room.shown.append(piece)
				ground.deepest = maxf(ground.deepest, -minf(piece["from"], piece["to"]))
		ground.rooms.append(room)
	return ground


## 各片段的頂面，以及片段之間、片段與層地板之間的落差面。層地板本身由呼叫端畫。
static func draw(mesher: ChunkMesher, ground: Ground) -> void:
	for room: Room in ground.rooms:
		for piece: Dictionary in room.shown:
			_top(mesher, piece)
		_drops(mesher, room)


## 坡面由低端到高端之間 from_part～to_part（0～1）的那一段。
static func slice(piece: Dictionary, from_part: float, to_part: float) -> Rect2:
	var rect: Rect2 = piece["rect"]
	var span: float = to_part - from_part
	match int(piece["dir"]):
		0: return Rect2(rect.position.x, rect.end.y - to_part * rect.size.y, rect.size.x, span * rect.size.y)
		1: return Rect2(rect.position.x + from_part * rect.size.x, rect.position.y, span * rect.size.x, rect.size.y)
		2: return Rect2(rect.position.x, rect.position.y + from_part * rect.size.y, rect.size.x, span * rect.size.y)
	return Rect2(rect.end.x - to_part * rect.size.x, rect.position.y, span * rect.size.x, rect.size.y)


## 一片坡面切成階梯：兩端各半個踏面，中間等寬，每階一樣高。
static func stairs(piece: Dictionary) -> Array[Dictionary]:
	var rise: float = float(piece["to"]) - float(piece["from"])
	var count: int = maxi(1, ceili(rise / STEP_RISE - EPSILON))
	var out: Array[Dictionary] = []
	for i: int in count + 1:
		var height: float = float(piece["from"]) + rise * i / count
		var rect: Rect2 = slice(piece, maxf(0.0, (i - 0.5) / count), minf(1.0, (i + 0.5) / count))
		out.append({"rect": rect, "from": height, "to": height, "dir": 0, "fill": piece["fill"]})
	return out


static func _top(mesher: ChunkMesher, piece: Dictionary) -> void:
	var points: PackedVector3Array = PackedVector3Array()
	for at: Vector2 in Ground.corners(piece["rect"]):
		points.append(Vector3(at.x, RoomRelief.sample(piece, at), at.y))
	var normal: Vector3 = (points[3] - points[0]).cross(points[1] - points[0]).normalized()
	mesher.poly("floor", points, normal)


## 把房間依所有片段的邊切成格子，相鄰兩格高度接不起來的地方補一面。
static func _drops(mesher: ChunkMesher, room: Room) -> void:
	var xs: PackedFloat32Array = _breaks(room, 0)
	var zs: PackedFloat32Array = _breaks(room, 1)
	var columns: int = xs.size() - 1
	var rows: int = zs.size() - 1
	var grid: Array[Dictionary] = []
	grid.resize(columns * rows)
	grid.fill(FLAT)
	for piece: Dictionary in room.shown:
		var rect: Rect2 = piece["rect"]
		for j: int in range(_index(zs, rect.position.y), _index(zs, rect.end.y)):
			for i: int in range(_index(xs, rect.position.x), _index(xs, rect.end.x)):
				grid[j * columns + i] = piece
	for j: int in rows:
		for i: int in columns:
			var here: Dictionary = grid[j * columns + i]
			if i + 1 < columns:
				_face(mesher, here, grid[j * columns + i + 1], Vector2(xs[i + 1], zs[j]), Vector2(xs[i + 1], zs[j + 1]), Vector2.RIGHT)
			if j + 1 < rows:
				_face(mesher, here, grid[(j + 1) * columns + i], Vector2(xs[i], zs[j + 1]), Vector2(xs[i + 1], zs[j + 1]), Vector2.DOWN)


static func _breaks(room: Room, axis: int) -> PackedFloat32Array:
	var values: PackedFloat32Array = [room.bounds.position[axis], room.bounds.end[axis]]
	for piece: Dictionary in room.shown:
		var rect: Rect2 = piece["rect"]
		values.append(rect.position[axis])
		values.append(rect.end[axis])
	values.sort()
	var out: PackedFloat32Array = [values[0]]
	for value: float in values:
		if value - out[out.size() - 1] > EPSILON:
			out.append(value)
	return out


## breaks 裡最接近 value 的索引。
static func _index(breaks: PackedFloat32Array, value: float) -> int:
	return breaks.bsearch(value - EPSILON)


## near 與 far 的共用邊 from～to，toward 是 near 指向 far 的方向。面朝向較低的一側。
static func _face(mesher: ChunkMesher, near: Dictionary, far: Dictionary, from: Vector2, to: Vector2, toward: Vector2) -> void:
	var first: float = RoomRelief.sample(near, from) - RoomRelief.sample(far, from)
	var last: float = RoomRelief.sample(near, to) - RoomRelief.sample(far, to)
	if absf(first) < EPSILON and absf(last) < EPSILON:
		return
	# 兩邊高低在中途對調時分成兩段
	if (first > EPSILON and last < -EPSILON) or (first < -EPSILON and last > EPSILON):
		var middle: Vector2 = from.lerp(to, first / (first - last))
		_face(mesher, near, far, from, middle, toward)
		_face(mesher, near, far, middle, to, toward)
		return
	var out: Vector2 = toward if first + last > 0.0 else -toward
	var high: Array[float] = []
	var low: Array[float] = []
	for at: Vector2 in [from, to]:
		high.append(maxf(RoomRelief.sample(near, at), RoomRelief.sample(far, at)))
		low.append(minf(RoomRelief.sample(near, at), RoomRelief.sample(far, at)))
	var normal: Vector3 = Vector3(out.x, 0, out.y)
	# 用地板材質：地毯、磁磚沿著落差包下去
	mesher.poly("floor", PackedVector3Array([_at(from, high[0]), _at(to, high[1]), _at(to, low[1]), _at(from, low[0])]), normal)
	if maxf(high[0] - low[0], high[1] - low[1]) >= LIP_MIN_DROP:
		_lip(mesher, from, to, out, high, low)


## 落差上緣的收邊條（頂面一條、側面一條）。坡邊落差太小的那一頭不畫，免得地上浮出一條線。
static func _lip(mesher: ChunkMesher, from: Vector2, to: Vector2, out: Vector2, high: Array[float], low: Array[float]) -> void:
	var first: float = high[0] - low[0]
	var last: float = high[1] - low[1]
	var start: float = 0.0
	var stop: float = 1.0
	if first < LIP_MIN_DROP:
		start = (LIP_MIN_DROP - first) / (last - first)
	elif last < LIP_MIN_DROP:
		stop = (LIP_MIN_DROP - first) / (last - first)
	var a: Vector2 = from.lerp(to, start) + out * LIFT
	var b: Vector2 = from.lerp(to, stop) + out * LIFT
	var top_a: float = lerpf(high[0], high[1], start) + LIFT
	var top_b: float = lerpf(high[0], high[1], stop) + LIFT
	mesher.poly("trim", PackedVector3Array([_at(a, top_a), _at(b, top_b), _at(b, top_b - LIP_HEIGHT), _at(a, top_a - LIP_HEIGHT)]), Vector3(out.x, 0, out.y))
	var inward: Vector2 = -out * (LIP_WIDTH + LIFT)
	mesher.poly("trim", PackedVector3Array([_at(a, top_a), _at(b, top_b), _at(b + inward, top_b), _at(a + inward, top_a)]), Vector3.UP)


static func _at(flat: Vector2, height: float) -> Vector3:
	return Vector3(flat.x, height, flat.y)
