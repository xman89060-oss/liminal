extends RefCounted
## 教室前牆的黑板：墨綠板面、木框、粉筆溝與板擦。房間模板以 params.blackboard 開啟。
## 掛在房間正面（rotation 所指的方向）那道牆上；課桌椅背對它是刻意的。
## 全部貼著牆、不加碰撞。板面比門牌更貼牆，剛好抽到這道牆時門牌仍蓋在黑板上。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")
const LookTextures: GDScript = preload("res://src/visual/look_textures.gd")

## 板面用的 surface 名稱：材質由本檔的 material() 產生
const SURFACE: String = "board"
const WIDTH: float = 4.8
const MIN_WIDTH: float = 1.6
const BOTTOM: float = 0.85
const TOP: float = 2.15
## 板面離牆面的距離；門牌離牆 6 mm
const LIFT: float = 0.003
## 兩端與牆角、門框的最小距離
const CORNER: float = 0.6
const DOOR_MARGIN: float = 0.2
const FRAME: float = 0.06
const TRAY_DEPTH: float = 0.1

const TEXTURE_SIZE: int = 256
## 貼圖一次重複涵蓋的公尺數
const TILE_METERS: float = 4.8
## 貼圖存的是相對於 TINT 的倍率，下面兩色就是打光前實際看到的顏色
const TINT: Color = Color(0.6, 0.66, 0.63)
const SLATE: Vector3 = Vector3(0.13, 0.225, 0.175)
const CHALK: Vector3 = Vector3(0.62, 0.68, 0.64)

static var _texture: ImageTexture


static func place(batch: PropBatch, plan: ChunkPlan, room: ChunkPlan.PlacedRoom, level: Dictionary, random: RandomNumberGenerator) -> void:
	var cell: float = level["cell_size"]
	var front: int = room.rotation % 4
	var width: float = free_width(plan, room, cell)
	if width < MIN_WIDTH:
		return
	var rect: Rect2 = Rect2(Vector2(room.rect.position) * cell, Vector2(room.rect.size) * cell)
	var middle: Vector2 = rect.get_center() + Vector2(MapGenerator.STEP[front]) * rect.size * 0.5
	batch.place(Vector3(middle.x, 0, middle.y), (front + 2) % 4)
	_build(batch, width, RoomLayout.WALL * cell / 2.0, random)


## 置中的黑板最多能多寬：避開牆角與這道牆上的開口。
static func free_width(plan: ChunkPlan, room: ChunkPlan.PlacedRoom, cell: float) -> float:
	var front: int = room.rotation % 4
	var along_x: bool = front % 2 == 0
	var count: int = room.rect.size.x if along_x else room.rect.size.y
	var center: float = count * cell * 0.5
	var reach: float = center - CORNER
	for i: int in count:
		var at: Vector2i = room.rect.position + (Vector2i(i, 0) if along_x else Vector2i(0, i))
		if front == MapGenerator.S:
			at.y = room.rect.end.y - 1
		elif front == MapGenerator.E:
			at.x = room.rect.end.x - 1
		var type: String = plan.openings.get(Vector3i(at.x, at.y, front), "")
		if type.is_empty():
			continue
		var gap: float = WallBoxes.DOOR_WIDTH if type == "door" else cell
		reach = minf(reach, absf((i + 0.5) * cell - center) - gap * 0.5 - DOOR_MARGIN)
	return minf(WIDTH, reach * 2.0)


## 原點在牆中線、正面朝 -Z；half 是牆厚的一半。
static func _build(batch: PropBatch, width: float, half: float, random: RandomNumberGenerator) -> void:
	var middle: float = (BOTTOM + TOP) * 0.5
	batch.plate(Vector3(0, middle, -half - LIFT), Vector2(width, TOP - BOTTOM), -1, SURFACE)
	var rail: float = -half - 0.015
	for y: float in [BOTTOM - FRAME * 0.5, TOP + FRAME * 0.5]:
		batch.box(Vector3(0, y, rail), Vector3(width + FRAME * 2.0, FRAME, 0.03), "trim")
	for x: float in [-1.0, 1.0]:
		batch.box(Vector3(x * (width + FRAME) * 0.5, middle, rail), Vector3(FRAME, TOP - BOTTOM, 0.03), "trim")
	# 粉筆溝與前緣的擋條
	var shelf: float = BOTTOM - FRAME - 0.011
	batch.box(Vector3(0, shelf, -half - TRAY_DEPTH * 0.5), Vector3(width, 0.022, TRAY_DEPTH), "trim")
	batch.box(Vector3(0, shelf + 0.02, -half - TRAY_DEPTH + 0.006), Vector3(width, 0.018, 0.012), "trim")
	# 板擦停的位置每間不同
	var at: float = random.randf_range(-0.4, 0.4) * width
	var felt: float = shelf + 0.011 + 0.009
	batch.box(Vector3(at, felt, -half - 0.05), Vector3(0.16, 0.018, 0.06), "trim")
	batch.box(Vector3(at, felt + 0.026, -half - 0.05), Vector3(0.16, 0.034, 0.06), "prop")


## 板面材質沿用牆的 shader 與燈光參數（不多編譯一個 shader），只換貼圖與顏色。
static func material(look: LevelLook) -> Material:
	if look.has_meta(SURFACE):
		return look.get_meta(SURFACE)
	var wall: ShaderMaterial = look.material("wall") as ShaderMaterial
	if wall == null:
		return look.material("trim")
	var result: ShaderMaterial = wall.duplicate()
	var params: Dictionary = {
		"albedo_texture": texture(),
		"tile_meters": TILE_METERS,
		"tint": TINT,
		"foot_shade": 0.0,
		"dado_height": 0.0,
		"relief_strength": 0.0,
		"detail_strength": 0.05,
		"specular_amount": 0.12,
		"specular_power": 22.0,
		"grime_strength": 0.12,
	}
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	look.set_meta(SURFACE, result)
	return result


## 擦過但沒擦乾淨的板面：板擦的弧痕，加上幾行認不出來的殘字。
static func texture() -> ImageTexture:
	if _texture != null:
		return _texture
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = "L6/blackboard".hash()
	var grain: PackedByteArray = LookTextures._noise(TEXTURE_SIZE, "L6/blackboard".hash() & 0x7fffffff, 0.12)
	var dust: PackedFloat32Array = PackedFloat32Array()
	dust.resize(TEXTURE_SIZE * TEXTURE_SIZE)
	for i: int in dust.size():
		dust[i] = 0.02 + maxf(0.0, grain[i] / 255.0 - 0.42) * 0.3
	for i: int in 60:
		var from: Vector2 = Vector2(random.randf(), random.randf()) * TEXTURE_SIZE
		var along: Vector2 = Vector2.from_angle(random.randf_range(-0.45, 0.45)) * random.randf_range(20.0, 80.0)
		_stroke(dust, from, from + along, random.randf_range(4.0, 11.0), random.randf_range(0.06, 0.17))
	# 板面高度只用到貼圖 v 約 0.55～0.82 的橫帶（v = -世界高度 / TILE_METERS）
	for row: int in [152, 171, 190]:
		var x: float = random.randf_range(0.0, TEXTURE_SIZE)
		var last: float = x + random.randf_range(120.0, 210.0)
		while x < last:
			x = _word(dust, Vector2(x, row + 10.0), random) + random.randf_range(7.0, 12.0)
	var data: PackedByteArray = PackedByteArray()
	data.resize(dust.size() * 3)
	var base: Vector3 = Vector3(TINT.r, TINT.g, TINT.b) * LookTextures.RANGE
	for i: int in dust.size():
		var stored: Vector3 = SLATE.lerp(CHALK, clampf(dust[i], 0.0, 1.0)) / base * 255.0
		data[i * 3] = clampi(roundi(stored.x), 0, 255)
		data[i * 3 + 1] = clampi(roundi(stored.y), 0, 255)
		data[i * 3 + 2] = clampi(roundi(stored.z), 0, 255)
	var image: Image = Image.create_from_data(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	_texture = ImageTexture.create_from_image(image)
	return _texture


## 一個連筆的詞：一圈接一圈、高矮不一，像字又認不出來。baseline 是字的底線，傳回詞尾的 x。
static func _word(dust: PackedFloat32Array, baseline: Vector2, random: RandomNumberGenerator) -> float:
	var x: float = baseline.x
	var at: Vector2 = baseline
	var strength: float = random.randf_range(0.14, 0.42)
	for letter: int in random.randi_range(2, 7):
		var height: float = random.randf_range(8.0, 11.0) if random.randf() < 0.18 else random.randf_range(3.0, 5.5)
		var width: float = random.randf_range(3.5, 5.5)
		var loop: float = random.randf_range(0.4, 2.4)
		for i: int in range(1, 7):
			var turn: float = TAU * i / 6.0
			var next: Vector2 = Vector2(x + width * i / 6.0 - loop * sin(turn), baseline.y - height * (1.0 - cos(turn)) * 0.5)
			next.y += random.randf_range(-0.6, 0.6)
			_stroke(dust, at, next, 0.9, strength)
			at = next
		x += width
	return x


## 邊緣漸淡的粗線段，超出貼圖邊界時接到另一側。
static func _stroke(dust: PackedFloat32Array, from: Vector2, to: Vector2, radius: float, strength: float) -> void:
	var low: Vector2i = Vector2i((from.min(to) - Vector2(radius, radius)).floor())
	var high: Vector2i = Vector2i((from.max(to) + Vector2(radius, radius)).ceil())
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			var point: Vector2 = Vector2(x, y)
			var near: float = point.distance_to(Geometry2D.get_closest_point_to_segment(point, from, to)) / radius
			if near < 1.0:
				dust[posmod(y, TEXTURE_SIZE) * TEXTURE_SIZE + posmod(x, TEXTURE_SIZE)] += strength * (1.0 - near * near)
