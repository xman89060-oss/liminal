extends LevelLook
## L5 辦公室：方塊地毯、淺灰隔間板、明架礦纖天花板、格柵燈盤。
## 冷白日光燈，部分燈已熄掉；加班區偏藍、像下班後忘了關燈。

## 圖樣名稱 -> 貼圖一次重複涵蓋的公尺數。天花板的格線要對齊燈盤（邊長 1 m、置中於 cell）。
const TILES: Dictionary = {"carpet_tiles": 1.0, "office_panels": 2.4, "office_ceiling": 1.0}
const SIZE: int = 256
const TROFFER: float = 1.0
const TROFFER_FRAME: float = 0.04
const LOUVRE: float = 0.022
## 熄掉的燈所占比例；theme.dead_lamp_rate 可覆寫
const DEAD_LAMPS: float = 0.12
const LAMINATE: Color = Color(0.64, 0.55, 0.43)
const GRAPHITE: Color = Color(0.16, 0.17, 0.19)

static var _textures: Dictionary = {}


## 蓋掉 RELIEF 的部分值
const SURFACE_FEEL: Dictionary = {
	"wall": {"relief_strength": 1.4, "detail_strength": 0.18},
	"floor": {"relief_strength": 0.8, "specular_amount": 0.0},
	"ceiling": {"relief_strength": 1.6},
}


## 掃描材質：隔間板布面、地毯毛面、礦纖板
const SCANS: Dictionary = {
	"wall": {"name": "fabric", "meters": 0.6, "overlay": 0.7, "normal": 0.7, "rough": 0.2},
	"floor": {"name": "carpet_office", "meters": 1.0, "overlay": 1.0, "rough": 0.0},
	"ceiling": {"name": "stucco", "meters": 0.8, "overlay": 0.8, "rough": 0.2},
}


func environment(zone: Dictionary) -> Environment:
	var result: Environment = super(zone)
	var light: float = zone.get("light", 1.0)
	# 越暗的區域越偏藍，像只剩走道燈的夜間辦公室
	var night: float = clampf((1.0 - light) * 1.8, 0.0, 1.0)
	var haze: Color = _color("wall", Color.GRAY).darkened(0.55 + 0.3 * maxf(0.0, 1.0 - light))
	haze = haze.lerp(Color(haze.r * 0.7, haze.g * 0.85, haze.b * 1.15), night)
	result.background_color = haze
	result.fog_light_color = haze
	result.ambient_light_color = Color.WHITE.lerp(Color(0.74, 0.83, 1.0), night)
	result.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	result.tonemap_white = 4.0
	result.tonemap_exposure = 1.25
	return result


func _build_material(surface: String) -> Material:
	match surface:
		"prop":
			return _surface_material(surface, LAMINATE, 0.3)
		"trim":
			return _surface_material(surface, _color("trim", GRAPHITE), 0.0)
	return super(surface)


func _surface_material(surface: String, color: Color, foot_shade: float) -> ShaderMaterial:
	var pattern: String = {"wall": "office_panels", "floor": "carpet_tiles", "ceiling": "office_ceiling"}.get(surface, "grain")
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = SURFACE_SHADER
	var params: Dictionary = {
		"albedo_texture": texture(pattern) if TILES.has(pattern) else LookTextures.create(pattern, "%s/%s" % [_id, surface]),
		"tile_meters": TILES.get(pattern, LookTextures.TILE_METERS.get(pattern, 2.0)),
		"tint": color,
		"foot_shade": foot_shade,
		"lamp_strength": 1.0,
		"lamp_spacing": _cell,
		"lamp_height": _height,
		"lamp_off_rate": _dead_rate(),
		"lamp_flicker_rate": float(_theme.get("flicker_rate", 0.0)),
		"lamp_color": _color("light", Color.WHITE),
		"fill_light": 0.46,
		"shadow_tint": Color(0.76, 0.82, 0.92),
		"grime_map": LookTextures.grime("L5/grime"),
		# 剛被丟下不久：只有淡淡的使用痕跡
		"grime_strength": {"wall": 0.2, "floor": 0.4, "ceiling": 0.3}.get(surface, 0.12),
		"film": 0.75,
	}
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result


func _dead_rate() -> float:
	return float(_theme.get("dead_lamp_rate", DEAD_LAMPS))


## 方形格柵燈盤：燈面、外框，以及燈面前的兩向格片。
func _build_lamp() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer: Array[Vector2] = _corners(Vector2.ONE * TROFFER * 0.5)
	var inner: Array[Vector2] = _corners(Vector2.ONE * (TROFFER * 0.5 - TROFFER_FRAME))
	var metal: Color = Color(0.72, 0.72, 0.72)
	_add_quad(tool, inner, Color.WHITE)
	for i: int in 4:
		var next: int = (i + 1) % 4
		_add_quad(tool, [outer[i], outer[next], inner[next], inner[i]], metal)
	var reach: float = TROFFER * 0.5 - TROFFER_FRAME
	var blade: Color = Color(0.5, 0.5, 0.5)
	for at: float in [-0.25, 0.0, 0.25]:
		_add_blade(tool, Rect2(-reach, at - LOUVRE * 0.5, reach * 2.0, LOUVRE), blade)
	for at: float in [-0.16, 0.16]:
		_add_blade(tool, Rect2(at - LOUVRE * 0.5, -reach, LOUVRE, reach * 2.0), blade)
	var mesh: ArrayMesh = tool.commit()
	var material_lamp: ShaderMaterial = ShaderMaterial.new()
	material_lamp.shader = LAMP_SHADER
	material_lamp.set_shader_parameter("light_color", _color("light", Color.WHITE))
	material_lamp.set_shader_parameter("flicker_rate", float(_theme.get("flicker_rate", 0.0)))
	material_lamp.set_shader_parameter("lamp_off_rate", _dead_rate())
	material_lamp.set_shader_parameter("lamp_spacing", _cell)
	material_lamp.set_shader_parameter("intensity", 1.6)
	mesh.surface_set_material(0, material_lamp)
	return mesh


## 比燈面再低一點的格片，避免深度衝突。
func _add_blade(tool: SurfaceTool, rect: Rect2, color: Color) -> void:
	var points: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for index: int in [0, 2, 1, 0, 3, 2]:
		var point: Vector2 = points[index]
		tool.set_color(color)
		tool.set_normal(Vector3.DOWN)
		tool.set_uv2(point)
		tool.add_vertex(Vector3(point.x, -LAMP_DROP - 0.004, point.y))


static func texture(pattern: String) -> ImageTexture:
	if not _textures.has(pattern):
		_textures[pattern] = build_texture(pattern)
	return _textures[pattern]


## 不經快取；同樣的圖樣永遠得到同樣的像素。格式與 look_textures.gd 相同（明暗倍率 / RANGE）。
static func build_texture(pattern: String) -> ImageTexture:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = pattern.hash()
	var seed_value: int = pattern.hash() & 0x7fffffff
	var broad: PackedByteArray = LookTextures._noise(SIZE, seed_value, 0.02)
	var fine: PackedByteArray = LookTextures._noise(SIZE, seed_value + 1, 0.16)
	var marks: PackedFloat32Array = _marks(pattern, random)
	var data: PackedByteArray = PackedByteArray()
	data.resize(SIZE * SIZE * 3)
	var at: int = 0
	for y: int in SIZE:
		for x: int in SIZE:
			var low: float = broad[at] / 255.0 - 0.5
			var high: float = fine[at] / 255.0 - 0.5
			var factor: float = 1.0
			# 偏暖（泛黃、雜色紗線）的程度
			var warm: float = 0.0
			match pattern:
				"carpet_tiles":
					factor = _carpet_tile(x, y) + low * 0.1
					warm = maxf(0.0, high) * 0.35
				"office_panels":
					factor = _panel(x, y) + low * 0.08
					warm = maxf(0.0, -low) * 0.15
				"office_ceiling":
					factor = _ceiling_tile(x, y) + low * 0.05 + random.randf_range(-0.03, 0.03)
					if random.randf() < 0.05 and _ceiling_tile(x, y) == 1.0:
						factor -= 0.14
			factor -= marks[at]
			var stored: float = factor / LookTextures.RANGE * 255.0
			data[at * 3] = clampi(roundi(stored), 0, 255)
			data[at * 3 + 1] = clampi(roundi(stored * (1.0 - warm * 0.12)), 0, 255)
			data[at * 3 + 2] = clampi(roundi(stored * (1.0 - warm * 0.4)), 0, 255)
			at += 1
	var image: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## 零散的短痕跡（要扣掉的亮度）：牆上椅背高度的刮痕、礦纖板的裂紋。
static func _marks(pattern: String, random: RandomNumberGenerator) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(SIZE * SIZE)
	if pattern == "office_panels":
		# 貼圖往上每 2.4 m 重複；第 150～185 列約在離地 0.65～1.0 m
		for i: int in 34:
			var row: int = random.randi_range(150, 185)
			var from: int = random.randi_range(0, SIZE - 1)
			var strength: float = random.randf_range(0.03, 0.1)
			for step: int in random.randi_range(2, 9):
				result[row * SIZE + (from + step) % SIZE] = strength
	elif pattern == "office_ceiling":
		for i: int in 420:
			var x: int = random.randi_range(0, SIZE - 1)
			var y: int = random.randi_range(0, SIZE - 1)
			var slant: int = random.randi_range(-1, 1)
			for step: int in random.randi_range(2, 6):
				var px: int = (x + step) % SIZE
				var py: int = posmod(y + step * slant / 2, SIZE)
				if _ceiling_tile(px, py) == 1.0:
					result[py * SIZE + px] = 0.1
	return result


## 2×2 塊 50 cm 方塊地毯，相鄰兩塊明暗不同，接縫略深。毛面由掃描材質提供。
static func _carpet_tile(x: int, y: int) -> float:
	var half: int = SIZE / 2
	var sideways: bool = (x / half + y / half) % 2 == 0
	if x % half == 0 or y % half == 0:
		return 0.74
	return 1.05 if sideways else 0.94


## 1.2 m 寬的隔間板：鋁壓條與陰影縫。織紋由掃描材質提供。
static func _panel(x: int, y: int) -> float:
	var local: int = x % (SIZE / 2)
	if local < 2:
		return 1.14
	if local == 2 or local == SIZE / 2 - 1:
		return 0.7
	return 1.0


## 2×2 片 50 cm 礦纖板與白色明架。
static func _ceiling_tile(x: int, y: int) -> float:
	var half: int = SIZE / 2
	var lx: int = x % half
	var ly: int = y % half
	if lx < 4 or ly < 4:
		return 1.1
	if lx < 6 or ly < 6:
		return 0.7
	if lx >= half - 2 or ly >= half - 2:
		return 0.85
	return 1.0


func _scan(surface: String) -> Dictionary:
	return SCANS.get(surface, {})


func _relief(surface: String) -> Dictionary:
	return super(surface).merged(SURFACE_FEEL.get(surface, {}), true)
