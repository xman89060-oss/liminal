extends RefCounted
## L7 的程序貼圖：牆（含牆裙與防撞扶手）與塑膠地磚。
## 同樣的圖樣永遠得到同樣的像素；格式與 look_textures.gd 相同（明暗倍率 / RANGE）。

const LookTextures: GDScript = preload("res://src/visual/look_textures.gd")

## 牆面貼圖涵蓋的公尺數。要高過最高的房間（手術室 4.48 m），牆裙才不會在高處又出現一次。
const WALL_METERS: float = 4.8
const WALL_SIZE: Vector2i = Vector2i(256, 512)
## 4×4 片 60 cm 地磚
const FLOOR_METERS: float = 2.4
const FLOOR_SIZE: int = 256
## 牆面各層的高度（公尺）
const SKIRTING_TOP: float = 0.1
const RAIL_BOTTOM: float = 0.84
const RAIL_TOP: float = 0.98
const DADO_TOP: float = 1.12
## 各層顏色以這個牆色為基準換算成倍率，牆換色（錯色牆通道）時整面一起偏移
const PAINT: Color = Color("#cfd8d2")
const DADO: Color = Color("#86a398")
const RAIL: Color = Color("#b3a790")
const SKIRTING: Color = Color("#4c5955")

static var _textures: Dictionary = {}


static func texture(pattern: String) -> ImageTexture:
	if not _textures.has(pattern):
		_textures[pattern] = build_texture(pattern)
	return _textures[pattern]


## 不經快取；同樣的圖樣永遠得到同樣的像素。格式與 look_textures.gd 相同（明暗倍率 / RANGE）。
static func build_texture(pattern: String) -> ImageTexture:
	var image: Image = _wall_image() if pattern == "wall" else _floor_image()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## 牆面高度 height（公尺）處的顏色，以相對於 PAINT 的倍率表示。
static func wall_layer(height: float) -> Vector3:
	var color: Color = PAINT
	var shade: float = 1.0
	if height < SKIRTING_TOP:
		color = SKIRTING
		if height > SKIRTING_TOP - 0.012:
			shade = 1.25
	elif height < RAIL_BOTTOM:
		color = DADO
		# 扶手投下的影子
		shade = 1.0 - 0.3 * smoothstep(RAIL_BOTTOM - 0.09, RAIL_BOTTOM, height)
	elif height < RAIL_TOP:
		color = RAIL
		# 圓弧斷面：上緣受光、下緣背光
		shade = lerpf(0.66, 1.2, smoothstep(RAIL_BOTTOM, RAIL_TOP - 0.02, height))
	elif height < DADO_TOP:
		color = DADO
	elif height < DADO_TOP + 0.02:
		color = DADO
		shade = 0.72
	return Vector3(color.r / PAINT.r, color.g / PAINT.g, color.b / PAINT.b) * shade


static func _wall_image() -> Image:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = "L7/wall".hash()
	var seed_value: int = "L7/wall".hash() & 0x7fffffff
	# 雜訊只產生正方形，縱向取樣兩次
	var broad: PackedByteArray = LookTextures._noise(WALL_SIZE.x, seed_value, 0.025)
	var fine: PackedByteArray = LookTextures._noise(WALL_SIZE.x, seed_value + 1, 0.16)
	var marks: PackedFloat32Array = _wall_marks(random)
	var data: PackedByteArray = PackedByteArray()
	data.resize(WALL_SIZE.x * WALL_SIZE.y * 3)
	var at: int = 0
	for y: int in WALL_SIZE.y:
		var layer: Vector3 = wall_layer((1.0 - (y + 0.5) / WALL_SIZE.y) * WALL_METERS) / LookTextures.RANGE * 255.0
		for x: int in WALL_SIZE.x:
			var noise_at: int = (y % WALL_SIZE.x) * WALL_SIZE.x + x
			var factor: float = 1.0 + (broad[noise_at] / 255.0 - 0.5) * 0.09 + (fine[noise_at] / 255.0 - 0.5) * 0.05
			factor += random.randf_range(-0.02, 0.02) - marks[at]
			data[at * 3] = clampi(roundi(layer.x * factor), 0, 255)
			data[at * 3 + 1] = clampi(roundi(layer.y * factor), 0, 255)
			data[at * 3 + 2] = clampi(roundi(layer.z * factor), 0, 255)
			at += 1
	return Image.create_from_data(WALL_SIZE.x, WALL_SIZE.y, false, Image.FORMAT_RGB8, data)


## 要扣掉的亮度：推床撞出的橫向刮痕、踢痕，以及撕掉公告後顏色不同的方塊。
static func _wall_marks(random: RandomNumberGenerator) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(WALL_SIZE.x * WALL_SIZE.y)
	# [最低高度, 最高高度, 條數, 最長像素]
	for band: Array in [[0.55, 0.82, 26, 24], [0.12, 0.3, 30, 6], [0.86, 0.95, 10, 12]]:
		for i: int in band[2]:
			var row: int = roundi((1.0 - random.randf_range(band[0], band[1]) / WALL_METERS) * WALL_SIZE.y)
			var from: int = random.randi_range(0, WALL_SIZE.x - 1)
			var strength: float = random.randf_range(0.05, 0.16)
			for step: int in random.randi_range(2, band[3]):
				result[row * WALL_SIZE.x + (from + step) % WALL_SIZE.x] = strength
	# 公告欄留下的淺色方塊（扣負值 = 變亮）與四角膠帶痕
	var sheet: Rect2i = Rect2i(150, roundi((1.0 - 1.85 / WALL_METERS) * WALL_SIZE.y), 26, 42)
	for y: int in range(sheet.position.y, sheet.end.y):
		for x: int in range(sheet.position.x, sheet.end.x):
			var corner: bool = (x - sheet.position.x < 4 or sheet.end.x - x <= 4) and (y - sheet.position.y < 5 or sheet.end.y - y <= 5)
			result[y * WALL_SIZE.x + x] = 0.09 if corner else -0.04
	return result


## 2.4 m 見方、4×4 片塑膠地磚：每片深淺略有不同、撒滿碎粒、接縫很細，還有推床的輪痕。
static func _floor_image() -> Image:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = "L7/floor".hash()
	var broad: PackedByteArray = LookTextures._noise(FLOOR_SIZE, "L7/floor".hash() & 0x7fffffff, 0.02)
	var tile: int = FLOOR_SIZE / 4
	var shades: PackedFloat32Array = PackedFloat32Array()
	for i: int in 16:
		shades.append(random.randf_range(-0.045, 0.045))
	var tracks: PackedFloat32Array = PackedFloat32Array()
	tracks.resize(FLOOR_SIZE * FLOOR_SIZE)
	for i: int in 14:
		var x: float = random.randf_range(0.0, FLOOR_SIZE)
		var y: float = random.randf_range(0.0, FLOOR_SIZE)
		var heading: float = random.randf_range(0.0, TAU)
		var bend: float = random.randf_range(-0.025, 0.025)
		var strength: float = random.randf_range(0.04, 0.09)
		for step: int in random.randi_range(30, 110):
			heading += bend
			x += cos(heading)
			y += sin(heading)
			tracks[posmod(int(y), FLOOR_SIZE) * FLOOR_SIZE + posmod(int(x), FLOOR_SIZE)] = strength
	var data: PackedByteArray = PackedByteArray()
	data.resize(FLOOR_SIZE * FLOOR_SIZE * 3)
	var at: int = 0
	for y: int in FLOOR_SIZE:
		for x: int in FLOOR_SIZE:
			var factor: float = 1.0 + shades[(y / tile) * 4 + x / tile] + (broad[at] / 255.0 - 0.5) * 0.1
			var fleck: float = random.randf()
			if fleck < 0.05:
				factor -= 0.17
			elif fleck > 0.95:
				factor += 0.14
			if x % tile == 0 or y % tile == 0:
				factor = 0.74
			factor -= tracks[at]
			var stored: int = clampi(roundi(factor / LookTextures.RANGE * 255.0), 0, 255)
			data[at * 3] = stored
			data[at * 3 + 1] = stored
			data[at * 3 + 2] = stored
			at += 1
	return Image.create_from_data(FLOOR_SIZE, FLOOR_SIZE, false, Image.FORMAT_RGB8, data)
