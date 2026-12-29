class_name PassagePlacement
extends RefCounted
## 在通道房間內決定通道的位置與朝向。只用 ChunkPlan 與樓層資料，結果可重現。
##
## 靠牆的通道：原點在某一段房間邊界的中點（地面），local +Z 指向房內。
## 地洞：原點在某個 cell 的中央。

## 牆以 cell 邊界線為中心，厚 0.05 × cell_size（見 RoomBuilder），所以離邊界的距離隨 cell 改變。
const HALF_WALL_RATIO: float = 0.025
const GAP: float = 0.02
const DOOR_WIDTH: float = 1.2
const DOOR_CELL_RATIO: float = 0.6
## 門前要淨空的深度
const CLEARANCE_DEPTH: float = 1.0
const HOLE_RADIUS: float = 0.8

## 各外觀佔用的寬與深（公尺）。wall 的寬度隨 cell 改變。
const SIZES: Dictionary = {
	"door": Vector2(2.2, 0.15),
	"elevator": Vector2(1.8, 1.3),
	"stairs": Vector2(1.5, 1.8),
}


## 邊界線到通道背面的距離：剛好貼在牆面前。
static func inset(cell_size: float) -> float:
	return cell_size * HALF_WALL_RATIO + GAP


## 深度不含 inset。
static func footprint_size(kind: String, cell_size: float) -> Vector2:
	if kind == "hole":
		return Vector2(HOLE_RADIUS, HOLE_RADIUS) * 2.0
	if kind == "wall":
		return Vector2(cell_size - inset(cell_size) * 2.0, 0.2)
	return SIZES[kind]


## 通道在 chunk 座標中的位置與朝向。
static func find(plan: ChunkPlan, level: Dictionary) -> Transform3D:
	var room: ChunkPlan.PlacedRoom = plan.rooms[plan.passage_room]
	var cell_size: float = level["cell_size"]
	var zones: Array[Rect2] = door_zones(plan, cell_size)
	var candidates: Array[Transform3D] = _hole_candidates(plan, room, cell_size, zones) if plan.passage_kind == "hole" else _wall_candidates(plan, room, cell_size)

	var clear: Array[Transform3D] = []
	var best: Transform3D = candidates[0]
	var best_overlap: float = INF
	for candidate: Transform3D in candidates:
		var overlap: float = _overlap(footprint(plan.passage_kind, candidate, cell_size), zones)
		if overlap <= 0.0:
			clear.append(candidate)
		if overlap < best_overlap:
			best = candidate
			best_overlap = overlap
	if clear.is_empty():
		return best
	if plan.passage_kind != "hole":
		clear = _facing_doors(clear, zones)
	return clear[MapRandom.rng([room.seed, "passage"]).randi_range(0, clear.size() - 1)]


## 佔地範圍（chunk 座標的 XZ 平面）。
static func footprint(kind: String, placement: Transform3D, cell_size: float) -> Rect2:
	var size: Vector2 = footprint_size(kind, cell_size)
	var from_z: float = -size.y / 2.0 if kind == "hole" else inset(cell_size)
	var a: Vector3 = placement * Vector3(-size.x / 2.0, 0.0, from_z)
	var b: Vector3 = placement * Vector3(size.x / 2.0, 0.0, from_z + size.y)
	return Rect2(a.x, a.z, b.x - a.x, b.z - a.z).abs()


## 通道房間每個實際開口前方的淨空區。
static func door_zones(plan: ChunkPlan, cell_size: float) -> Array[Rect2]:
	var rect: Rect2i = plan.rooms[plan.passage_room].rect
	var width: float = minf(DOOR_WIDTH, cell_size * DOOR_CELL_RATIO)
	var out: Array[Rect2] = []
	for opening: Vector3i in plan.openings:
		if not rect.has_point(Vector2i(opening.x, opening.y)) or not _on_boundary(rect, opening):
			continue
		var edge: Transform3D = _edge(Vector2i(opening.x, opening.y), opening.z, cell_size)
		var a: Vector3 = edge * Vector3(-width / 2.0, 0.0, 0.0)
		var b: Vector3 = edge * Vector3(width / 2.0, 0.0, CLEARANCE_DEPTH)
		out.append(Rect2(a.x, a.z, b.x - a.x, b.z - a.z).abs())
	return out


## 進門時要看得到通道的正面，而不是側板。
static func _facing_doors(candidates: Array[Transform3D], zones: Array[Rect2]) -> Array[Transform3D]:
	var scores: PackedFloat32Array = []
	var best: float = -1.0
	for candidate: Transform3D in candidates:
		var score: float = -1.0
		for zone: Rect2 in zones:
			var local: Vector3 = candidate.affine_inverse() * Vector3(zone.get_center().x, 0.0, zone.get_center().y)
			score = maxf(score, local.z / maxf(local.length(), 0.001))
		scores.append(score)
		best = maxf(best, score)
	var out: Array[Transform3D] = []
	for i: int in candidates.size():
		if scores[i] >= best - 0.15:
			out.append(candidates[i])
	return out


static func _overlap(rect: Rect2, zones: Array[Rect2]) -> float:
	var total: float = 0.0
	for zone: Rect2 in zones:
		total += rect.intersection(zone).get_area()
	return total


## 沒有開口的房間邊界段。
static func _wall_candidates(plan: ChunkPlan, room: ChunkPlan.PlacedRoom, cell_size: float) -> Array[Transform3D]:
	var free: Array[Transform3D] = []
	var all: Array[Transform3D] = []
	for z: int in range(room.rect.position.y, room.rect.end.y):
		for x: int in range(room.rect.position.x, room.rect.end.x):
			for direction: int in 4:
				var key: Vector3i = Vector3i(x, z, direction)
				if not _on_boundary(room.rect, key):
					continue
				var edge: Transform3D = _edge(Vector2i(x, z), direction, cell_size)
				all.append(edge)
				if not plan.openings.has(key):
					free.append(edge)
	return all if free.is_empty() else free


## 半格間距的落點中，挑不擋門且離門最遠的，走過房間時才不會誤踩。
static func _hole_candidates(plan: ChunkPlan, room: ChunkPlan.PlacedRoom, cell_size: float, zones: Array[Rect2]) -> Array[Transform3D]:
	var origin: Vector2 = Vector2(room.rect.position) * cell_size
	var inside: Rect2 = Rect2(origin, Vector2(room.rect.size) * cell_size).grow(-(HOLE_RADIUS + inset(cell_size) - 0.001))
	var all: Array[Transform3D] = []
	var clear: Array[Transform3D] = []
	for j: int in range(1, room.rect.size.y * 2):
		for i: int in range(1, room.rect.size.x * 2):
			var point: Vector2 = origin + Vector2(i, j) * cell_size / 2.0
			if not inside.has_point(point):
				continue
			var placement: Transform3D = Transform3D(Basis.IDENTITY, Vector3(point.x, 0.0, point.y))
			all.append(placement)
			if _overlap(footprint("hole", placement, cell_size), zones) <= 0.0:
				clear.append(placement)

	var pool: Array[Transform3D] = all if clear.is_empty() else clear
	var distances: PackedFloat32Array = []
	var farthest: float = 0.0
	for placement: Transform3D in pool:
		var nearest: float = INF
		for zone: Rect2 in zones:
			nearest = minf(nearest, zone.get_center().distance_to(Vector2(placement.origin.x, placement.origin.z)))
		distances.append(nearest)
		farthest = maxf(farthest, nearest)
	var out: Array[Transform3D] = []
	for i: int in pool.size():
		if distances[i] >= farthest - 0.5:
			out.append(pool[i])
	return out


static func _on_boundary(rect: Rect2i, edge: Vector3i) -> bool:
	return not rect.has_point(Vector2i(edge.x, edge.y) + MapGenerator.STEP[edge.z])


static func _edge(cell: Vector2i, direction: int, cell_size: float) -> Transform3D:
	var step: Vector2 = Vector2(MapGenerator.STEP[direction])
	var middle: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5) + step * 0.5) * cell_size
	# local +Z 要朝房內，也就是開口方向的反向
	return Transform3D(Basis(Vector3.UP, atan2(-step.x, -step.y)), Vector3(middle.x, 0.0, middle.y))
