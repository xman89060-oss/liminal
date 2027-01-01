class_name RoomRelief
extends RefCounted
## 房間地板高低差的純幾何（docs/vertical.md「高低差」）。建構、落點、讀檔、驗證器都用同一份。
## 座標是 chunk 本地公尺，高度相對該層地板；結果只由模板與房間擺放決定。
## 片段：{"rect": Rect2, "from": float, "to": float, "dir": int, "fill": String}。
## from == to 是平面（dir 固定 0）；否則是坡面，沿 dir（上坡方向，0～3 = N/E/S/W）由 from 升到 to。

## 坡道水平長相對高差的預設值與下限
const DEFAULT_RUN: float = 2.5
const MIN_RUN: float = 2.4
## fill -> 液面相對層地板的高度
const LIQUID_LEVEL: Dictionary = {"water": -0.12, "balls": -0.2}
const DIRS: Array[String] = ["N", "E", "S", "W"]
const EPSILON: float = 0.001


## 只列高度不是 0 的部分。
static func pieces(room: ChunkPlan.PlacedRoom, level: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for feature: Dictionary in room.template.get("relief", []):
		out.append_array(feature_pieces(feature, room, float(level["cell_size"])))
	return out


## 單一下沉區或高台。下沉區的坡道在 rect 內，高台的坡道從 rect 向外伸。
## 下沉區的坡道只能在同一邊或兩對邊（由驗證器把關），否則轉角會重疊。
static func feature_pieces(feature: Dictionary, room: ChunkPlan.PlacedRoom, cell: float) -> Array[Dictionary]:
	var pit: bool = feature["type"] == "pit"
	var height: float = -float(feature["depth"]) if pit else float(feature["height"])
	var run: float = float(feature.get("run", absf(height) * DEFAULT_RUN))
	var fill: String = feature.get("fill", "")
	var area: Rect2 = _placed_rect(feature["rect"], room, cell)
	var flat: Rect2 = area
	var out: Array[Dictionary] = []
	for side_name: String in feature["ramps"]:
		var side: int = (DIRS.find(side_name) + room.rotation) % 4
		if pit:
			out.append({"rect": _strip(area, side, run), "from": height, "to": 0.0, "dir": side, "fill": fill})
			flat = flat.grow_individual(-run if side == 3 else 0.0, -run if side == 0 else 0.0, -run if side == 1 else 0.0, -run if side == 2 else 0.0)
		else:
			var outer: Rect2 = area.grow_individual(run if side == 3 else 0.0, run if side == 0 else 0.0, run if side == 1 else 0.0, run if side == 2 else 0.0)
			out.append({"rect": _strip(outer, side, run), "from": 0.0, "to": height, "dir": (side + 2) % 4, "fill": fill})
	# 兩對邊的坡道在中間會合時沒有平底
	if flat.size.x > EPSILON and flat.size.y > EPSILON:
		out.append({"rect": flat, "from": height, "to": height, "dir": 0, "fill": fill})
	return out


## point 是 chunk 本地公尺（x, z）；chunk 外與平地回傳 0。
static func height_at(plan: ChunkPlan, level: Dictionary, point: Vector2) -> float:
	var cell: float = level["cell_size"]
	var x: int = floori(point.x / cell)
	var z: int = floori(point.y / cell)
	if x < 0 or x >= MapGenerator.SIZE or z < 0 or z >= MapGenerator.SIZE:
		return 0.0
	for piece: Dictionary in pieces(plan.rooms[plan.room_at(x, z)], level):
		if (piece["rect"] as Rect2).has_point(point):
			return sample(piece, point)
	return 0.0


## 片段在該點的高度；超出片段的點取最近的邊。
static func sample(piece: Dictionary, point: Vector2) -> float:
	if piece["from"] == piece["to"]:
		return piece["to"]
	var rect: Rect2 = piece["rect"]
	var along: float = 0.0
	match int(piece["dir"]):
		0: along = (rect.end.y - point.y) / rect.size.y
		1: along = (point.x - rect.position.x) / rect.size.x
		2: along = (point.y - rect.position.y) / rect.size.y
		3: along = (rect.end.x - point.x) / rect.size.x
	return lerpf(piece["from"], piece["to"], clampf(along, 0.0, 1.0))


## 模板的 [x, z, w, d]（cell、旋轉前、相對房間）轉成 chunk 本地公尺，轉法與 socket 相同。
static func _placed_rect(raw: Array, room: ChunkPlan.PlacedRoom, cell: float) -> Rect2:
	var footprint: Array = room.template["footprint"]
	var size: Vector2 = Vector2(footprint[0], footprint[1])
	var rect: Rect2 = Rect2(raw[0], raw[1], raw[2], raw[3])
	for i: int in room.rotation:
		rect = Rect2(size.y - rect.end.y, rect.position.x, rect.size.y, rect.size.x)
		size = Vector2(size.y, size.x)
	return Rect2((Vector2(room.rect.position) + rect.position) * cell, rect.size * cell)


## rect 內貼著 side 那一邊、厚度 thickness 的長條。
static func _strip(rect: Rect2, side: int, thickness: float) -> Rect2:
	match side:
		0: return Rect2(rect.position.x, rect.position.y, rect.size.x, thickness)
		1: return Rect2(rect.end.x - thickness, rect.position.y, thickness, rect.size.y)
		2: return Rect2(rect.position.x, rect.end.y - thickness, rect.size.x, thickness)
	return Rect2(rect.position.x, rect.position.y, thickness, rect.size.y)
