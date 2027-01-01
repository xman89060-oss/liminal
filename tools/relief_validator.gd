extends "res://tools/validator_base.gd"
## 房間高低差的資料規則（docs/vertical.md「高低差」），長度單位公尺。

const PIT_DEPTH: float = 1.0
## 最低層與單層世界可以挖得比較深
const PIT_DEPTH_LOWEST: float = 1.4
const PLATFORM_HEIGHT: float = 1.2
const PLATFORM_HEADROOM: float = 2.0
## 高低差離房間邊界的距離，門口與牆腳因此一律在層地板高度
const RELIEF_MARGIN: float = 1.0
const RAMP_WIDTH: float = 1.0
const PLAYER_RADIUS: float = 0.3
const SAME_HEIGHT: float = 0.01


func _check_relief(room: Dictionary, level: Dictionary, decks: Dictionary, registry: Dictionary) -> void:
	var id: String = room["id"]
	if not room["relief"] is Array:
		errors.append("%s: relief 必須是陣列" % id)
		return
	var tags: Array = room.get("tags", [])
	if "passage" in tags or "filler" in tags or "link" in tags or room.has("water") or room.get("params", {}).has("fixture"):
		errors.append("%s: passage、filler、link、固定物與有 water 的房間不可有 relief" % id)
	if not room.get("layout", "empty") in ["empty", "pillars"]:
		errors.append("%s: 有 relief 的房間 layout 只能是 empty 或 pillars" % id)
	var before: int = errors.size()
	var cell: float = level["cell_size"]
	var placed: ChunkPlan.PlacedRoom = _place(room, 0)
	var inner: Rect2 = Rect2(Vector2.ZERO, Vector2(placed.rect.size) * cell).grow(EPSILON - RELIEF_MARGIN)
	var used: Array[Rect2] = []
	for i: int in room["relief"].size():
		var where: String = "%s relief[%d]" % [id, i]
		var feature: Variant = room["relief"][i]
		if not _check_feature(feature, room, level, decks, registry, where):
			continue
		var rects: Array[Rect2] = []
		for piece: Dictionary in RoomRelief.feature_pieces(feature, placed, cell):
			rects.append(piece["rect"])
		if not rects.all(func(rect: Rect2) -> bool: return inner.encloses(rect)):
			errors.append("%s: 含坡道要離房間邊界 ≥ %.1f m" % [where, RELIEF_MARGIN])
		if rects.any(func(rect: Rect2) -> bool: return used.any(_overlaps.bind(rect))):
			errors.append("%s: 和其他高低差重疊" % where)
		used.append_array(rects)
	if errors.size() == before:
		_check_reachable(room, cell, id)


func _check_feature(feature: Variant, room: Dictionary, level: Dictionary, decks: Dictionary, registry: Dictionary, where: String) -> bool:
	if not feature is Dictionary or not feature.get("type") in registry.get("relief_types", []):
		errors.append("%s: type 必須是 pit 或 platform" % where)
		return false
	var pit: bool = feature["type"] == "pit"
	var size_key: String = "depth" if pit else "height"
	var allowed: Array = ["type", "rect", "ramps", "run", "steps", size_key]
	if pit:
		allowed.append("fill")
	var before: int = errors.size()
	if not _check_keys(feature, ["rect", "ramps", size_key], allowed, where):
		return false
	var rect: Variant = feature["rect"]
	if not _is_rect(rect, Vector2i(int(room["footprint"][0]), int(room["footprint"][1]))):
		errors.append("%s: rect 必須是房間內的 [x, z, w, d]" % where)
		return false
	var value: Variant = feature[size_key]
	if not _is_positive(value):
		errors.append("%s: %s 必須大於 0" % [where, size_key])
		return false
	if pit:
		var limit: float = PIT_DEPTH if _is_multi(decks) else PIT_DEPTH_LOWEST
		if value > limit + EPSILON:
			errors.append("%s: 下沉深度不可超過 %.1f m" % [where, limit])
	else:
		if value > PLATFORM_HEIGHT + EPSILON:
			errors.append("%s: 高台不可超過 %.1f m" % [where, PLATFORM_HEIGHT])
		if level["height"] * room.get("height_scale", 1) - value < PLATFORM_HEADROOM - EPSILON:
			errors.append("%s: 高台上的淨高要 ≥ %.1f m" % [where, PLATFORM_HEADROOM])
	var ramps: Variant = feature["ramps"]
	var sides: Dictionary = {}
	for side: Variant in (ramps if ramps is Array else []):
		if not side is String or not side in DIRS or sides.has(side):
			errors.append("%s: ramps 只能是不重複的 N、E、S、W" % where)
			return false
		sides[side] = true
	if sides.is_empty():
		errors.append("%s: ramps 至少要有一邊" % where)
		return false
	var run: Variant = feature.get("run", value * RoomRelief.DEFAULT_RUN)
	if not _is_number(run) or run < value * RoomRelief.MIN_RUN - EPSILON:
		errors.append("%s: run 要 ≥ 高差 × %.1f" % [where, RoomRelief.MIN_RUN])
		return false
	var cell: float = level["cell_size"]
	var along_x: int = int(sides.has("E")) + int(sides.has("W"))
	var along_z: int = int(sides.has("N")) + int(sides.has("S"))
	if pit:
		if along_x > 0 and along_z > 0:
			errors.append("%s: 下沉區的坡道只能在同一邊或兩對邊，相鄰邊會在轉角重疊" % where)
		elif along_x * run > rect[2] * cell + EPSILON or along_z * run > rect[3] * cell + EPSILON:
			errors.append("%s: 坡道比下沉區長" % where)
	if (along_z > 0 and rect[2] * cell < RAMP_WIDTH - EPSILON) or (along_x > 0 and rect[3] * cell < RAMP_WIDTH - EPSILON):
		errors.append("%s: 坡道寬要 ≥ %.1f m" % [where, RAMP_WIDTH])
	if not feature.get("steps", false) is bool:
		errors.append("%s: steps 必須是 true 或 false" % where)
	if feature.has("fill"):
		var fill: Variant = feature["fill"]
		if not fill in registry.get("fills", []) or not RoomRelief.LIQUID_LEVEL.has(fill):
			errors.append("%s: 未知 fill %s" % [where, fill])
		elif value <= -RoomRelief.LIQUID_LEVEL[fill]:
			errors.append("%s: 深度要超過 %s 的液面" % [where, fill])
	return errors.size() == before


## 沒有坡道的落差邊當成牆、柱子當成障礙，從房間外圍要走得到每一塊地面（下得去就走得回來）。
## 柱子的位置不隨房間旋轉，所以每個方向都要檢查。
func _check_reachable(room: Dictionary, cell: float, id: String) -> void:
	for turn: int in (4 if room.get("rotatable", true) else 1):
		if not _all_walkable(_place(room, turn), cell):
			errors.append("%s: 有走不到或下去回不來的區域（旋轉 %d 次）" % [id, turn])
			return


## 判斷玩家中心走得到哪裡：柱子與落差邊都佔掉玩家半徑的寬度，共用邊兩端高度相同才走得過去。
## 每塊空地與每一片坡面、平面都要走得到。
func _all_walkable(room: ChunkPlan.PlacedRoom, cell: float) -> bool:
	var pieces: Array[Dictionary] = RoomRelief.pieces(room, {"cell_size": cell})
	var blocked: Array[Rect2] = []
	if room.template.get("layout", "empty") == "pillars":
		for rect: Rect2 in RoomLayout.build(room):
			blocked.append(Rect2(rect.position * cell, rect.size * cell).grow(PLAYER_RADIUS))
	var size: Vector2 = Vector2(room.rect.size) * cell
	var rects: Array[Rect2] = []
	for piece: Dictionary in pieces:
		rects.append(piece["rect"])
	blocked.append_array(_wall_zones(pieces, _breaks(rects, size.x, 0), _breaks(rects, size.y, 1)))
	rects.append_array(blocked)
	var xs: PackedFloat32Array = _breaks(rects, size.x, 0)
	var zs: PackedFloat32Array = _breaks(rects, size.y, 1)
	var columns: int = xs.size() - 1
	var rows: int = zs.size() - 1
	# 每格是一個片段，玩家中心到不了的是 null
	var grid: Array = []
	for j: int in rows:
		for i: int in columns:
			var center: Vector2 = Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) / 2.0
			var taken: bool = blocked.any(func(rect: Rect2) -> bool: return rect.has_point(center))
			grid.append(null if taken else _piece_at(pieces, center))
	# 第 0 格是房間角落，一定是平地
	var seen: Dictionary = {0: true}
	var queue: Array[int] = [0]
	while not queue.is_empty():
		var index: int = queue.pop_back()
		var at: Vector2i = Vector2i(index % columns, index / columns)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + step
			if next.x < 0 or next.x >= columns or next.y < 0 or next.y >= rows:
				continue
			var other: int = next.y * columns + next.x
			if seen.has(other) or grid[other] == null:
				continue
			var from: Vector2 = Vector2(xs[maxi(at.x, next.x)], zs[at.y]) if step.x != 0 else Vector2(xs[at.x], zs[maxi(at.y, next.y)])
			var to: Vector2 = Vector2(from.x, zs[at.y + 1]) if step.x != 0 else Vector2(xs[at.x + 1], from.y)
			if [from, to].all(func(p: Vector2) -> bool: return absf(RoomRelief.sample(grid[index], p) - RoomRelief.sample(grid[other], p)) < SAME_HEIGHT):
				seen[other] = true
				queue.append(other)
	var reached: Array = seen.keys().map(func(i: int) -> Dictionary: return grid[i])
	return seen.size() == grid.size() - grid.count(null) and pieces.all(func(piece: Dictionary) -> bool: return piece in reached)


## 高度接不起來的邊對較低的一側是牆，玩家中心要離它一個半徑；較高的一側只是落差。
func _wall_zones(pieces: Array[Dictionary], xs: PackedFloat32Array, zs: PackedFloat32Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for j: int in zs.size() - 1:
		for i: int in xs.size() - 1:
			var here: Dictionary = _piece_at(pieces, Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) / 2.0)
			if i + 2 < xs.size():
				var east: Dictionary = _piece_at(pieces, Vector2(xs[i + 1] + xs[i + 2], zs[j] + zs[j + 1]) / 2.0)
				_add_walls(out, here, east, Vector2(xs[i + 1], zs[j]), Vector2(xs[i + 1], zs[j + 1]), Vector2.RIGHT)
			if j + 2 < zs.size():
				var south: Dictionary = _piece_at(pieces, Vector2(xs[i] + xs[i + 1], zs[j + 1] + zs[j + 2]) / 2.0)
				_add_walls(out, here, south, Vector2(xs[i], zs[j + 1]), Vector2(xs[i + 1], zs[j + 1]), Vector2.DOWN)
	return out


## from～to 是 a、b 的共用邊，toward 是 a 指向 b 的單位向量。
func _add_walls(out: Array[Rect2], a: Dictionary, b: Dictionary, from: Vector2, to: Vector2, toward: Vector2) -> void:
	var first: float = RoomRelief.sample(a, from) - RoomRelief.sample(b, from)
	var last: float = RoomRelief.sample(a, to) - RoomRelief.sample(b, to)
	var margin: Vector2 = (Vector2.ONE - toward) * PLAYER_RADIUS
	var zone: Rect2 = Rect2(from - margin, to - from + margin * 2.0 + toward * PLAYER_RADIUS)
	if minf(first, last) <= -SAME_HEIGHT:
		out.append(Rect2(zone.position - toward * PLAYER_RADIUS, zone.size))
	if maxf(first, last) >= SAME_HEIGHT:
		out.append(zone)


func _piece_at(pieces: Array[Dictionary], point: Vector2) -> Dictionary:
	for piece: Dictionary in pieces:
		if (piece["rect"] as Rect2).has_point(point):
			return piece
	return {"from": 0.0, "to": 0.0}


## 房間兩端加上所有矩形在該軸的邊，切出的每格內高度是同一個平面。
func _breaks(rects: Array[Rect2], length: float, axis: int) -> PackedFloat32Array:
	var values: PackedFloat32Array = [0.0, length]
	for rect: Rect2 in rects:
		values.append(clampf(rect.position[axis], 0.0, length))
		values.append(clampf(rect.end[axis], 0.0, length))
	return _merged(values)


func _merged(values: PackedFloat32Array) -> PackedFloat32Array:
	values.sort()
	var out: PackedFloat32Array = [values[0]]
	for value: float in values:
		if value - out[out.size() - 1] > EPSILON:
			out.append(value)
	return out


func _place(room: Dictionary, turn: int) -> ChunkPlan.PlacedRoom:
	var size: Vector2i = Vector2i(int(room["footprint"][0]), int(room["footprint"][1]))
	var placed: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	placed.template = room
	placed.rotation = turn
	placed.rect = Rect2i(Vector2i.ZERO, size if turn % 2 == 0 else Vector2i(size.y, size.x))
	return placed


func _overlaps(a: Rect2, b: Rect2) -> bool:
	var both: Rect2 = a.intersection(b)
	return both.size.x > EPSILON and both.size.y > EPSILON
