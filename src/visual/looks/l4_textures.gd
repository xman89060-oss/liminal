extends RefCounted
## L4 旅館的程序貼圖：緞紋壁紙、幾何花紋地毯、石膏天花板。同樣的輸入永遠得到同樣的像素。

const LookTextures: GDScript = preload("res://src/visual/look_textures.gd")

## 貼圖名稱 -> 一次重複涵蓋的公尺數。plaster 剛好一個 cell，花飾才會對準燈具。
const TILES: Dictionary = {"damask": 0.9, "carpet": 1.5, "plaster": 3.0}
const TEXTURE_SIZE: int = 256
## 圖案單元的邊長像素
const MOTIF: int = 128

static var _textures: Dictionary = {}


## 有快取。damask、plaster 只存明暗（由 tint 上色），carpet 直接存顏色。
static func texture(kind: String, color: Color, accent: Color = Color.WHITE) -> ImageTexture:
	var key: String = "carpet|%s|%s" % [color.to_html(false), accent.to_html(false)] if kind == "carpet" else kind
	if not _textures.has(key):
		_textures[key] = build_texture(kind, color, accent)
	return _textures[key]


## 不經快取。同樣的輸入永遠得到同樣的像素。
static func build_texture(kind: String, color: Color, accent: Color) -> ImageTexture:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = ("L4/" + kind).hash()
	var seed_value: int = ("L4/" + kind).hash() & 0x7fffffff
	var broad: PackedByteArray = LookTextures._noise(TEXTURE_SIZE, seed_value, 0.02)
	var fine: PackedByteArray = LookTextures._noise(TEXTURE_SIZE, seed_value + 1, 0.17)
	var motif: PackedFloat32Array = _damask_motif() if kind == "damask" else PackedFloat32Array()
	var weave: PackedByteArray = _carpet_motif() if kind == "carpet" else PackedByteArray()
	# 地毯的四色：底色、暗紋、舊金、墨綠藍
	var palette: Array[Color] = [color, color.darkened(0.55), accent.darkened(0.38).lerp(color, 0.15), Color.from_hsv(fposmod(color.h + 0.55, 1.0), color.s * 0.75, color.v * 0.55)]
	var data: PackedByteArray = PackedByteArray()
	data.resize(TEXTURE_SIZE * TEXTURE_SIZE * 3)
	var at: int = 0
	for y: int in TEXTURE_SIZE:
		for x: int in TEXTURE_SIZE:
			var low: float = broad[at] / 255.0 - 0.5
			var high: float = fine[at] / 255.0 - 0.5
			var shade: Color = Color.WHITE
			var factor: float = 1.0
			# 泛黃、受潮的程度
			var warm: float = 0.0
			match kind:
				"damask":
					# 上下錯半格排列
					var row: int = (y + (MOTIF / 2 if (x / MOTIF) % 2 == 1 else 0)) % MOTIF
					factor = 0.92 + 0.22 * motif[row * MOTIF + x % MOTIF] + low * 0.14 + high * 0.1 + random.randf_range(-0.035, 0.035)
					warm = maxf(0.0, -low) * 0.4
				"carpet":
					shade = palette[weave[(y % MOTIF) * MOTIF + x % MOTIF]]
					factor = 1.0 + low * 0.22 + high * 0.3 + random.randf_range(-0.17, 0.17)
				"plaster":
					factor = _plaster(x, y) + low * 0.08 + random.randf_range(-0.022, 0.022)
					warm = maxf(0.0, -low) * 0.3
			var stored: float = factor / LookTextures.RANGE * 255.0
			data[at * 3] = clampi(roundi(stored * shade.r), 0, 255)
			data[at * 3 + 1] = clampi(roundi(stored * shade.g * (1.0 - warm * 0.12)), 0, 255)
			data[at * 3 + 2] = clampi(roundi(stored * shade.b * (1.0 - warm * 0.4)), 0, 255)
			at += 1
	var image: Image = Image.create_from_data(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## 一個緞紋花樣單元的覆蓋率（0 底紋，1 花紋），左右對稱。
static func _damask_motif() -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(MOTIF * MOTIF)
	for y: int in MOTIF:
		for x: int in MOTIF:
			var total: float = 0.0
			# 每像素取 4 點，邊緣才不會鋸齒
			for sample: int in 4:
				var u: float = (x + 0.25 + 0.5 * (sample % 2)) / MOTIF * 2.0 - 1.0
				var v: float = (y + 0.25 + 0.5 * (sample / 2)) / MOTIF * 2.0 - 1.0
				total += _damask(absf(u), v)
			result[y * MOTIF + x] = total * 0.25
	return result


## 洋蔥形的葱頭框，框內一朵扇形棕櫚葉紋。
static func _damask(a: float, v: float) -> float:
	var frame: float = 0.475 * (1.0 + cos(PI * v))
	if absf(a - frame) < 0.045 or absf(a - frame + 0.13) < 0.014:
		return 1.0
	# 扇形展開的葉片
	for petal: int in 3:
		var direction: Vector2 = Vector2.from_angle(-PI / 2.0 + petal * 0.55)
		var from_base: Vector2 = Vector2(a, v - 0.28) - direction * (0.33 - petal * 0.035)
		var reach: float = from_base.dot(direction) / (0.23 - petal * 0.025)
		var across: float = from_base.cross(direction) / 0.062
		if reach * reach + across * across < 1.0:
			return 1.0
	# 花萼、垂飾與框外的小菱花
	if Vector2(a / 0.2, (v - 0.33) / 0.045).length() < 1.0 or a + absf(v - 0.52) * 0.55 < 0.085:
		return 1.0
	if Vector2(a / 0.06, (v + 0.52) / 0.13).length() < 1.0:
		return 1.0
	return 1.0 if (1.0 - a) + (1.0 - absf(v)) < 0.2 else 0.0


## 地毯花樣單元，每像素是色盤索引：相連的八角框、角落菱形、中央團花。
static func _carpet_motif() -> PackedByteArray:
	var result: PackedByteArray = PackedByteArray()
	result.resize(MOTIF * MOTIF)
	for y: int in MOTIF:
		for x: int in MOTIF:
			var u: float = absf((x + 0.5) / MOTIF * 2.0 - 1.0)
			var v: float = absf((y + 0.5) / MOTIF * 2.0 - 1.0)
			var octagon: float = maxf(maxf(u, v), (u + v) * 0.7071)
			var corner: float = 2.0 - u - v
			var center: float = u + v
			var color: int = 0
			if corner < 0.46:
				color = 3 if corner < 0.34 else 2
				if corner < 0.14:
					color = 2
			elif octagon > 0.92:
				color = 1
			elif octagon > 0.83 or (octagon > 0.66 and octagon < 0.71):
				color = 2
			elif center < 0.13:
				color = 2
			elif center < 0.36 or (octagon > 0.71 and octagon < 0.83):
				color = 3 if center < 0.36 else 1
			elif center < 0.43:
				color = 2
			elif minf(u, v) < 0.045 or absf(u - v) < 0.05:
				color = 1
			result[y * MOTIF + x] = color
	return result


## 石膏天花板：cell 邊緣的梁線、內框，中央繞著燈具的花飾。
static func _plaster(x: int, y: int) -> float:
	var u: float = (x + 0.5) / TEXTURE_SIZE * 2.0 - 1.0
	var v: float = (y + 0.5) / TEXTURE_SIZE * 2.0 - 1.0
	if Vector2(u, v).length() > 0.4:
		return _plaster_at(u, v)
	# 只有圓形花飾需要多點取樣
	var half: float = 0.5 / TEXTURE_SIZE
	return (_plaster_at(u - half, v - half) + _plaster_at(u + half, v - half) + _plaster_at(u - half, v + half) + _plaster_at(u + half, v + half)) * 0.25


static func _plaster_at(u: float, v: float) -> float:
	var edge: float = maxf(absf(u), absf(v))
	var radius: float = Vector2(u, v).length()
	if edge > 0.9:
		return 1.05
	if edge > 0.872:
		return 0.7
	if edge > 0.85:
		return 1.13
	if absf(edge - 0.7) < 0.012:
		return 0.82
	if absf(edge - 0.68) < 0.008:
		return 1.1
	if radius > 0.36:
		return 1.0
	if radius > 0.33:
		return 0.8
	if radius > 0.3:
		return 1.11
	if radius > 0.2:
		return 1.0 + 0.1 * cos(atan2(v, u) * 16.0)
	return 0.82 if radius > 0.18 else 1.04
