extends LevelLook
## L2 管線層：潮濕混凝土、鏽蝕鐵管、裝在鐵籠裡的琥珀色燈、積水；悶熱昏暗。

const L2_SHADER: Shader = preload("res://src/visual/looks/l2.gdshader")

## 與 l2.gdshader 的常數一致
enum Kind { WALL, FLOOR, CEILING, PIPE, PAINT }

## Kind -> relief.gdshaderinc 的參數。管線與漆面沒有方向固定的貼圖坡度。
const FEEL: Dictionary = {
	Kind.WALL: {"relief_strength": 1.2, "detail_strength": 0.0},
	Kind.FLOOR: {"detail_strength": 0.0},
	Kind.CEILING: {"detail_strength": 0.0},
	Kind.PIPE: {"detail_strength": 0.22, "object_light": 1.0},
	Kind.PAINT: {"detail_strength": 0.14, "object_light": 1.0},
}
## theme 沒寫 dead_lamp_rate 時的壞燈比例
const DEAD_LAMPS: float = 0.12
## 結構貼圖名稱 -> 一次重複涵蓋的公尺數
const TILES: Dictionary = {"concrete_wall": 2.4}
## 每種表面的掃描材質。overlay 為 0 的表面直接以掃描圖當底色
const SCANS: Dictionary = {
	Kind.WALL: {"name": "concrete_wall", "meters": 2.4, "overlay": 1.0, "normal": 1.0, "rough": 0.5},
	Kind.FLOOR: {"name": "concrete_rough", "meters": 2.0, "overlay": 0.0, "normal": 1.0, "rough": 0.8},
	Kind.CEILING: {"name": "concrete_plank", "meters": 2.4, "overlay": 0.0, "normal": 1.0, "rough": 0.3},
	Kind.PIPE: {"name": "rust", "meters": 1.2, "overlay": 0.0, "normal": 0.0, "rough": 0.6},
	Kind.PAINT: {"name": "plaster", "meters": 1.2, "overlay": 0.0, "normal": 0.0, "rough": 0.5},
}
## 燈面半寬、半深與燈具垂下的深度
const LENS: Vector2 = Vector2(0.52, 0.18)
const CAGE_DEPTH: float = 0.09

static var _textures: Dictionary = {}


## 這個世界用自己的 shader，參數在 FEEL。
func _relief(_surface: String) -> Dictionary:
	return {}


func environment(zone: Dictionary) -> Environment:
	var result: Environment = super(zone)
	var light: float = zone.get("light", 1.0)
	# 盡頭沒入悶熱的暗褐色；比一般區域亮的區域（鍋爐）偏紅
	var haze: Color = _color("wall", Color.GRAY).darkened(clampf(1.0 - 0.42 * light, 0.45, 0.9))
	haze = haze.lerp(Color(0.24, 0.08, 0.03), clampf((light - 1.0) * 6.0, 0.0, 0.7))
	result.background_color = haze
	result.fog_light_color = haze
	result.ambient_light_color = Color.WHITE
	result.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	result.tonemap_white = 4.0
	result.tonemap_exposure = 1.5
	return result


func _build_material(surface: String) -> Material:
	var wall: Color = _color("wall", Color(0.42, 0.35, 0.3))
	var floor_color: Color = _color("floor", Color(0.31, 0.28, 0.25))
	var ceiling: Color = _color("ceiling", Color(0.36, 0.31, 0.27))
	match surface:
		"wall":
			return _l2_material(Kind.WALL, "concrete_wall", _greyed(wall, 0.45).lightened(0.12), 0.0, 20.0)
		"pillar":
			return material("wall").duplicate()
		"floor":
			return _l2_material(Kind.FLOOR, "", _greyed(floor_color, 0.4).lightened(0.08), 0.08, 40.0)
		"ceiling":
			return _l2_material(Kind.CEILING, "", _greyed(ceiling, 0.3), 0.0, 20.0)
		"trim":
			return _l2_material(Kind.PIPE, "", wall.lerp(Color(0.3, 0.2, 0.15), 0.65), 0.65, 18.0)
		"prop":
			return _l2_material(Kind.PAINT, "", floor_color.lerp(Color(0.3, 0.36, 0.3), 0.65), 0.5, 40.0)
	return super(surface)


func _l2_material(kind: Kind, pattern: String, color: Color, gloss: float, gloss_power: float) -> ShaderMaterial:
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = L2_SHADER
	var scan: Dictionary = SCANS[kind]
	# pattern 空白代表沒有結構圖案，掃描圖直接當底色
	var structured: bool = not pattern.is_empty()
	var params: Dictionary = {
		"albedo_texture": _texture(pattern) if structured else LookTextures.scan(scan["name"]),
		"tile_meters": TILES[pattern] if structured else scan["meters"],
		"tint": color,
		"kind": kind,
		"gloss": gloss,
		"gloss_power": gloss_power,
		"grime_map": LookTextures.grime("L2/grime"),
		"lamp_spacing": _cell,
		"lamp_height": _height,
		"lamp_off_rate": float(_theme.get("dead_lamp_rate", DEAD_LAMPS)),
		"lamp_flicker_rate": float(_theme.get("flicker_rate", 0.0)),
		"lamp_color": _color("light", Color(1.0, 0.71, 0.42)),
		"lamp_strength": 2.6,
		"fill_light": 0.4,
		# 暗處偏冷，和琥珀色的燈拉開反差
		"shadow_tint": Color(0.74, 0.86, 0.9),
		"detail_map": LookTextures.detail(),
	}
	params.merge(FEEL[kind])
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	_apply_scan(result, scan)
	return result


static func _greyed(color: Color, amount: float) -> Color:
	var grey: float = color.get_luminance()
	return color.lerp(Color(grey, grey, grey), amount)


## 鐵籠燈：燈盒、兩支燈管的霧面蓋板，外面罩著鐵條。
func _build_lamp() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer: Vector2 = LENS + Vector2(0.05, 0.05)
	var lens: Array[Vector2] = _corners(LENS)
	var rim: Array[Vector2] = _corners(outer)
	var low: float = -CAGE_DEPTH
	_face(tool, _flat(lens, low), Vector3.DOWN, Color.WHITE)
	for i: int in 4:
		var next: int = (i + 1) % 4
		var ring: Array[Vector3] = [Vector3(rim[i].x, low, rim[i].y), Vector3(rim[next].x, low, rim[next].y), Vector3(lens[next].x, low, lens[next].y), Vector3(lens[i].x, low, lens[i].y)]
		_face(tool, ring, Vector3.DOWN, Color(0.3, 0.3, 0.3))
		var side: Array[Vector3] = [Vector3(rim[i].x, 0, rim[i].y), Vector3(rim[next].x, 0, rim[next].y), ring[1], ring[0]]
		var out: Vector2 = (rim[i] + rim[next]).normalized()
		_face(tool, side, Vector3(out.x, 0, out.y), Color(0.22, 0.22, 0.22))
	var bar_y: float = low - 0.025
	for x: float in [-0.36, -0.12, 0.12, 0.36]:
		_bar(tool, Vector2(x, 0), Vector2(0.012, outer.y), bar_y)
	for z: float in [-0.07, 0.07]:
		_bar(tool, Vector2(0, z), Vector2(outer.x, 0.008), bar_y)
	var mesh: ArrayMesh = tool.commit()
	var lamp: ShaderMaterial = ShaderMaterial.new()
	lamp.shader = LAMP_SHADER
	lamp.set_shader_parameter("light_color", _color("light", Color(1.0, 0.71, 0.42)) * Color(1.0, 0.88, 0.7))
	lamp.set_shader_parameter("flicker_rate", float(_theme.get("flicker_rate", 0.0)))
	lamp.set_shader_parameter("lamp_off_rate", float(_theme.get("dead_lamp_rate", DEAD_LAMPS)))
	lamp.set_shader_parameter("lamp_spacing", _cell)
	lamp.set_shader_parameter("intensity", 1.15)
	mesh.surface_set_material(0, lamp)
	return mesh


func _flat(points: Array[Vector2], y: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for point: Vector2 in points:
		result.append(Vector3(point.x, y, point.y))
	return result


func _bar(tool: SurfaceTool, center: Vector2, half: Vector2, y: float) -> void:
	var points: Array[Vector2] = _corners(half)
	for i: int in 4:
		points[i] += center
	_face(tool, _flat(points, y), Vector3.DOWN, Color(0.1, 0.1, 0.1))


## 四點依序繞一圈；自動選擇讓正面朝 normal 的繞向（Godot 以順時針為正面）。
func _face(tool: SurfaceTool, points: Array[Vector3], normal: Vector3, color: Color) -> void:
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	if (points[1] - points[0]).cross(points[2] - points[0]).dot(normal) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for index: int in order:
		tool.set_color(color)
		tool.set_normal(normal)
		tool.set_uv2(Vector2(points[index].x, points[index].z))
		tool.add_vertex(points[index])


static func _texture(pattern: String) -> ImageTexture:
	if not _textures.has(pattern):
		_textures[pattern] = build_texture(pattern)
	return _textures[pattern]


## 清水模牆的模板接縫與拉桿孔。不經快取；同名永遠得到同樣的像素，存的是明暗倍率 / LookTextures.RANGE。
static func build_texture(pattern: String) -> ImageTexture:
	var size: int = 256
	var broad: PackedByteArray = _cloud(size, ("L2/" + pattern).hash() & 0x7fffffff, 0.02)
	var data: PackedByteArray = PackedByteArray()
	data.resize(size * size * 3)
	var at: int = 0
	for y: int in size:
		for x: int in size:
			var low: float = broad[at] / 255.0 - 0.5
			var factor: float = 1.0 + low * 0.14 + _formwork(x, y)
			var warm: float = maxf(0.0, -low) * 0.4
			var stored: float = factor / LookTextures.RANGE * 255.0
			data[at * 3] = clampi(roundi(stored), 0, 255)
			data[at * 3 + 1] = clampi(roundi(stored * (1.0 - warm * 0.2)), 0, 255)
			data[at * 3 + 2] = clampi(roundi(stored * (1.0 - warm * 0.45)), 0, 255)
			at += 1
	var image: Image = Image.create_from_data(size, size, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _cloud(size: int, seed_value: int, frequency: float) -> PackedByteArray:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	var image: Image = noise.get_seamless_image(size, size)
	image.convert(Image.FORMAT_L8)
	return image.get_data()


## 灌漿模板：1.2 m 見方的接縫與四個拉桿孔。
static func _formwork(x: int, y: int) -> float:
	var lx: int = x % 128
	var ly: int = y % 128
	if lx == 0 or ly == 0:
		return -0.32
	if lx == 1 or ly == 1:
		return 0.12
	var dx: int = mini(absi(lx - 24), absi(lx - 104))
	var dy: int = mini(absi(ly - 24), absi(ly - 104))
	var distance: int = dx * dx + dy * dy
	if distance < 6:
		return -0.35
	return 0.08 if distance < 11 else 0.0
