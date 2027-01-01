class_name MapImage
extends RefCounted
## 把 ChunkPlan 畫成俯視圖，供檢視器與除錯使用。

const WALL_COLOR: Color = Color("#2b2a27")
const WATER_COLOR: Color = Color("#4fa3b5")
const CLUE_COLOR: Color = Color("#7a4fa0")
const PASSAGE_COLOR: Color = Color("#c8402f")
## 依 link_side：無、下端（往上）、上端（往下）、深井
const LINK_COLORS: Array[Color] = [Color.BLACK, Color("#d99a2b"), Color("#3b6ea8"), Color("#15130f")]
const OPENING_RATIO: Dictionary = {"door": 0.4, "open": 0.8, "wide": 1.0}


## px：每個 cell 的像素數。
static func draw(plan: ChunkPlan, level: Dictionary, px: int) -> Image:
	var size: int = MapGenerator.SIZE * px
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGB8)
	var base: Color = Color(level["theme"]["floor"]).lerp(Color.WHITE, 0.55) * float(plan.zone.get("light", 1.0))
	base.a = 1.0
	for index: int in plan.rooms.size():
		var room: ChunkPlan.PlacedRoom = plan.rooms[index]
		var color: Color = base
		if room.template.has("water"):
			color = base.lerp(WATER_COLOR, clampf(0.25 + float(room.template["water"]) * 0.5, 0.0, 0.8))
		if room.link_side != 0:
			color = LINK_COLORS[room.link_side]
		elif index == plan.passage_room:
			color = Color.LIME_GREEN if plan.passage_to == "ESCAPE" else PASSAGE_COLOR
		elif index == plan.clue_room:
			color = CLUE_COLOR
		elif room.has_tag("landmark") and not room.template.has("water"):
			color = base.lerp(Color("#3f7f8c"), 0.45)
		_fill(image, Rect2(room.rect), px, color)
	var wall: float = maxf(2.0 / px, 0.1)
	for z: int in MapGenerator.SIZE:
		for x: int in MapGenerator.SIZE:
			for dir: int in 4:
				_draw_edge(image, plan, x, z, dir, px, wall)
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		for rect: Rect2 in RoomLayout.build(room):
			_fill(image, rect, px, WALL_COLOR)
	return image


static func _draw_edge(image: Image, plan: ChunkPlan, x: int, z: int, dir: int, px: int, wall: float) -> void:
	var next: Vector2i = Vector2i(x, z) + MapGenerator.STEP[dir]
	var inside: bool = next.x >= 0 and next.y >= 0 and next.x < MapGenerator.SIZE and next.y < MapGenerator.SIZE
	if inside and plan.room_at(next.x, next.y) == plan.room_at(x, z):
		return
	var half: float = wall / 2
	var spans: Array[Vector2] = [Vector2(0, 1)]
	var type: String = plan.openings.get(Vector3i(x, z, dir), "")
	if type != "":
		var side: float = (1.0 - OPENING_RATIO[type]) / 2
		if side <= 0.0:
			return
		spans = [Vector2(0, side), Vector2(1 - side, 1)]
	for span: Vector2 in spans:
		match dir:
			MapGenerator.N: _fill(image, Rect2(x + span.x, z, span.y - span.x, half), px, WALL_COLOR)
			MapGenerator.S: _fill(image, Rect2(x + span.x, z + 1 - half, span.y - span.x, half), px, WALL_COLOR)
			MapGenerator.W: _fill(image, Rect2(x, z + span.x, half, span.y - span.x), px, WALL_COLOR)
			MapGenerator.E: _fill(image, Rect2(x + 1 - half, z + span.x, half, span.y - span.x), px, WALL_COLOR)


static func _fill(image: Image, rect: Rect2, px: int, color: Color) -> void:
	var from: Vector2i = Vector2i((rect.position * px).round())
	var to: Vector2i = Vector2i((rect.end * px).round())
	image.fill_rect(Rect2i(from, (to - from).max(Vector2i.ONE)), color)
