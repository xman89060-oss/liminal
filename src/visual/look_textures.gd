extends RefCounted
## 用程式產生可無縫重複的材質貼圖。同樣的輸入永遠得到同樣的像素。
## 貼圖只存明暗與泛黃，不含表面顏色（由 shader 的 tint 相乘），換色不必重新產生。
## 產生一次要數十毫秒，所以整個程式共用快取。

## 明暗倍率會超過 1，貼圖存「倍率 / RANGE」。與 surface.gdshader 的 SHADE_GAIN 一致。
const RANGE: float = 1.5

## 圖樣名稱 -> 貼圖一次重複涵蓋的公尺數
const TILE_METERS: Dictionary = {
	"grain": 2.0,
	"wallpaper": 1.2,
	"carpet": 1.6,
	"ceiling_tiles": 1.2,
}
## 圖樣名稱 -> 邊長像素
const SIZES: Dictionary = {"grain": 128, "wallpaper": 256, "carpet": 256, "ceiling_tiles": 256}


static var _cache: Dictionary = {}


static func create(pattern: String, seed_text: String) -> ImageTexture:
	var key: String = pattern + "|" + seed_text
	if not _cache.has(key):
		_cache[key] = build(pattern, seed_text)
	return _cache[key]


## 不經快取。
static func build(pattern: String, seed_text: String) -> ImageTexture:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_text.hash()
	var size: int = SIZES.get(pattern, 128)
	var seed_value: int = seed_text.hash() & 0x7fffffff
	# 大塊斑駁與細顆粒。直接讀位元組，比逐點呼叫 get_pixel 快得多
	var broad: PackedByteArray = _noise(size, seed_value, 0.02 if size > 128 else 0.04)
	var fine: PackedByteArray = _noise(size, seed_value + 1, 0.16)
	var data: PackedByteArray = PackedByteArray()
	data.resize(size * size * 3)
	var i: int = 0
	var at: int = 0
	for y: int in size:
		for x: int in size:
			var low: float = broad[at] / 255.0 - 0.5
			var high: float = fine[at] / 255.0 - 0.5
			var factor: float = 1.0
			# 偏暖（泛黃、受潮）的程度
			var warm: float = 0.0
			match pattern:
				"wallpaper":
					factor = _wallpaper(x, y) + low * 0.1 + high * 0.06 + random.randf_range(-0.025, 0.025)
					warm = maxf(0.0, -low) * 0.35
				"carpet":
					factor = _carpet(x, y) + low * 0.16 + high * 0.28 + random.randf_range(-0.2, 0.2)
					warm = maxf(0.0, high) * 0.3
				"ceiling_tiles":
					factor = _ceiling_tiles(x, y, size) + low * 0.07 + random.randf_range(-0.035, 0.035)
					# 礦纖板的蟲蛀狀孔洞與針孔
					if (absf(high - 0.17) < 0.035 or random.randf() < 0.035) and _ceiling_tiles(x, y, size) < 1.01:
						factor -= 0.2
				_:
					factor = 1.0 + low * 0.1 + random.randf_range(-0.03, 0.03)
			var stored: float = factor / RANGE * 255.0
			data[i] = clampi(roundi(stored), 0, 255)
			data[i + 1] = clampi(roundi(stored * (1.0 - warm * 0.12)), 0, 255)
			data[i + 2] = clampi(roundi(stored * (1.0 - warm * 0.4)), 0, 255)
			i += 3
			at += 1
	var image: Image = Image.create_from_data(size, size, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## 細顆粒的法線圖（relief.gdshaderinc），所有世界共用。
static func detail() -> ImageTexture:
	const KEY: String = "detail"
	if not _cache.has(KEY):
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.seed = KEY.hash() & 0x7fffffff
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.07
		noise.fractal_octaves = 4
		noise.fractal_gain = 0.65
		var image: Image = noise.get_seamless_image(256, 256)
		image.bump_map_to_normal_map(5.0)
		image.generate_mipmaps()
		_cache[KEY] = ImageTexture.create_from_image(image)
	return _cache[KEY]


## 污漬分布圖，所有表面以不同比例取樣。
static func grime(seed_text: String) -> ImageTexture:
	var key: String = "grime|" + seed_text
	if _cache.has(key):
		return _cache[key]
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_text.hash() & 0x7fffffff
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.018
	noise.fractal_octaves = 4
	var image: Image = noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


static func _noise(size: int, seed_value: int, frequency: float) -> PackedByteArray:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	var image: Image = noise.get_seamless_image(size, size)
	image.convert(Image.FORMAT_L8)
	return image.get_data()


## 褪色壁紙：很淡的直條、成對細線與小花紋，每半幅有一道接縫。
static func _wallpaper(x: int, y: int) -> float:
	var local_x: int = x % 32
	var factor: float = 1.0 if (x / 32) % 2 == 0 else 0.955
	if local_x == 3 or local_x == 7:
		factor -= 0.075
	# 錯位排列的小箭形花紋
	var row: int = (y + (16 if (x / 32) % 2 == 1 else 0)) % 32
	var dx: int = absi(local_x - 20)
	if dx <= 5 and (row == 10 + dx or row == 11 + dx):
		factor -= 0.13
	# 接縫：一側翹起受光，一側有陰影
	var seam: int = x % 128
	if seam == 0:
		factor = 0.82
	elif seam == 1:
		factor = 1.07
	return factor


## 圈毛地毯：交錯排列的毛圈。
static func _carpet(x: int, y: int) -> float:
	var row: int = y / 4
	var cx: int = (x + (2 if row % 2 == 1 else 0)) % 4
	var cy: int = y % 4
	return 1.07 if cx == 1 and cy == 1 else (0.88 if cx == 3 or cy == 3 else 1.0)


## 2×2 片天花板礦纖板，片與片之間是略凸的金屬骨架。回傳大於 1 的位置是骨架。
static func _ceiling_tiles(x: int, y: int, size: int) -> float:
	var half: int = size / 2
	var lx: int = x % half
	var ly: int = y % half
	if lx < 4 or ly < 4:
		return 1.06
	if lx < 6 or ly < 6:
		return 0.66
	if lx >= half - 2 or ly >= half - 2:
		return 0.82
	return 1.0
