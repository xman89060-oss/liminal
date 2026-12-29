extends RefCounted
## 走入水中的階梯平台：沿房間長邊，中央是平台，兩端階梯伸進水裡，側邊有不鏽鋼扶手。
## 可走上去：碰撞是穿過每階踏面中點的斜坡。

const Fixture: GDScript = preload("res://src/build3d/fixtures/fixture.gd")
const Parts: GDScript = preload("res://src/build3d/fixtures/parts.gd")

const RISER: float = 0.15
const TREAD: float = 0.36
const NOSING: float = 0.07
const RAIL_HEIGHT: float = 0.9
const RAIL_RADIUS: float = 0.028
## 扶手離平台側緣的距離
const RAIL_INSET: float = 0.1
## 擋住從側面走上斜坡的薄牆厚度
const GUARD: float = 0.06


class Frame:
	extends RefCounted
	var center: Vector3
	var along: Vector3
	var across: Vector3
	var risers: int
	var height: float
	var deck: float
	var half_width: float

	func at(u: float, v: float, y: float) -> Vector3:
		return center + along * u + across * v + Vector3.UP * y

	## 從中心到最下面一階前緣的距離
	func reach() -> float:
		return deck + (risers - 1) * TREAD


static func _frame(room: ChunkPlan.PlacedRoom, level: Dictionary) -> Frame:
	var params: Dictionary = room.template.get("params", {})
	var cell: float = level["cell_size"]
	var frame: Frame = Frame.new()
	var middle: Vector2 = (Vector2(room.rect.position) + Vector2(room.rect.size) / 2.0) * cell
	frame.center = Vector3(middle.x, 0, middle.y)
	frame.along = Vector3.RIGHT if room.rect.size.x >= room.rect.size.y else Vector3.BACK
	frame.across = Vector3.BACK if frame.along == Vector3.RIGHT else Vector3.RIGHT
	frame.risers = int(params.get("risers", 5))
	frame.height = frame.risers * RISER
	frame.deck = float(params.get("deck", 3.0)) / 2.0
	frame.half_width = float(params.get("width", 3.6)) / 2.0
	return frame


static func shape(fixture: Fixture, room: ChunkPlan.PlacedRoom, level: Dictionary) -> void:
	var frame: Frame = _frame(room, level)
	var w: float = frame.half_width
	var bottom: float = frame.reach() + TREAD / 2.0
	# 平台的碰撞只到斜坡頂端為止；做到平台邊緣的話，方塊的角會凸出斜坡把人擋住
	var top: float = frame.deck - TREAD / 2.0
	fixture.boxes.append(_bounds([frame.at(-top, -w, 0), frame.at(top, w, frame.height)]))
	for end: float in [-1.0, 1.0]:
		var ramp: PackedVector3Array = PackedVector3Array()
		for v: float in [-w, w]:
			ramp.append(frame.at(end * bottom, v, 0))
			ramp.append(frame.at(end * top, v, frame.height))
			ramp.append(frame.at(end * top, v, 0))
		fixture.hulls.append(ramp)
		for side: float in [-1.0, 1.0]:
			var guard: PackedVector3Array = PackedVector3Array()
			for v: float in [side * (w - RAIL_INSET), side * (w - RAIL_INSET - GUARD)]:
				guard.append(frame.at(end * bottom, v, 0))
				guard.append(frame.at(end * bottom, v, RAIL_HEIGHT))
				guard.append(frame.at(end * frame.deck, v, frame.height + RAIL_HEIGHT))
				guard.append(frame.at(end * frame.deck, v, 0))
			fixture.hulls.append(guard)
	var whole: AABB = _bounds([frame.at(-bottom, -w, 0), frame.at(bottom, w, frame.height)])
	fixture.footprints.append(whole)


static func draw(mesher: ChunkMesher, room: ChunkPlan.PlacedRoom, level: Dictionary) -> void:
	var frame: Frame = _frame(room, level)
	var w: float = frame.half_width
	Parts.block(mesher, "wall", _bounds([frame.at(-frame.deck, -w, 0), frame.at(frame.deck, w, frame.height)]), "floor")
	for end: float in [-1.0, 1.0]:
		for i: int in frame.risers - 1:
			var near: float = frame.deck + (frame.risers - 2 - i) * TREAD
			Parts.block(mesher, "wall", _bounds([frame.at(end * near, -w, 0), frame.at(end * (near + TREAD), w, (i + 1) * RISER)]), "floor")
		# 每一階前緣的深色止滑磚，水裡也看得出階梯的輪廓
		for i: int in frame.risers:
			var edge: float = frame.deck + (frame.risers - 1 - i) * TREAD
			var y: float = (i + 1) * RISER
			Parts.block(mesher, "trim", _bounds([frame.at(end * (edge - NOSING), -w - 0.005, y - 0.03), frame.at(end * (edge + 0.012), w + 0.005, y + 0.006)]))
		for side: float in [-1.0, 1.0]:
			_rail(mesher, frame, end, side * (w - RAIL_INSET - GUARD / 2.0))
	for side: float in [-1.0, 1.0]:
		Parts.block(mesher, "trim", _bounds([frame.at(-frame.deck, side * (w - NOSING), frame.height - 0.03), frame.at(frame.deck, side * (w + 0.012), frame.height + 0.006)]))


## 從平台立起、沿著階梯斜下、再彎進水裡的扶手。
static func _rail(mesher: ChunkMesher, frame: Frame, end: float, v: float) -> void:
	var start: float = frame.deck - 0.35
	var stop: float = frame.reach() + TREAD * 0.4
	var high: float = frame.height + RAIL_HEIGHT
	var path: PackedVector3Array = PackedVector3Array([
		frame.at(end * start, v, frame.height),
		frame.at(end * start, v, high - 0.1),
		frame.at(end * (start + 0.03), v, high - 0.03),
		frame.at(end * (start + 0.1), v, high),
		frame.at(end * frame.deck, v, high),
		frame.at(end * (stop - 0.1), v, RAIL_HEIGHT + 0.04),
		frame.at(end * (stop - 0.02), v, RAIL_HEIGHT - 0.04),
		frame.at(end * stop, v, RAIL_HEIGHT - 0.14),
		frame.at(end * stop, v, 0),
	])
	Parts.pipe(mesher, "steel", path, frame.across, RAIL_RADIUS)
	for u: float in [start, stop]:
		Parts.ring(mesher, "steel", frame.at(end * u, v, (frame.height if u == start else 0.0) + 0.012), Vector3.UP, RAIL_RADIUS, 0.07, 10)


static func _bounds(points: Array) -> AABB:
	var out: AABB = AABB(points[0], Vector3.ZERO)
	for point: Vector3 in points:
		out = out.expand(point)
	return out
