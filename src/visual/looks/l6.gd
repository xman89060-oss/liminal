extends LevelLook
## L6 學校：打蠟磨石子地板、下半漆成綠色的牆、白漆天花板與裸燈管日光燈。
## 挑高的房間（體育館、禮堂）改鋪木地板，球場中圈多畫了一圈。傍晚區像放學後沒關的燈。
## 牆裙與木地板是在 surface.gdshader 插入幾段程式，燈光、陰影、污漬沿用同一套。

## 圖樣名稱 -> 貼圖一次重複涵蓋的公尺數
const TILES: Dictionary = {"terrazzo": 1.2, "school_plaster": 2.0, "school_ceiling": 1.2}
const PATTERNS: Dictionary = {"wall": "school_plaster", "floor": "terrazzo", "ceiling": "school_ceiling"}
const SIZE: int = 256
## 一般房間的牆裙高度；挑高房間改成 2 m 的木護牆（寫在 shader 裡）
const DADO_HEIGHT: float = 1.2
## 熄掉的燈所占比例；theme.dead_lamp_rate 可覆寫
const DEAD_LAMPS: float = 0.08
## 燈座與燈管的（長, 寬）
const TRAY: Vector2 = Vector2(1.3, 0.36)
const TRAY_DEPTH: float = 0.05
const TUBE: Vector2 = Vector2(1.2, 0.07)
## 燈管離中線的距離，與 lamp.gdshader 的亮帶位置一致
const TUBE_OFFSET: float = 0.13
const WOOD: Color = Color(0.64, 0.45, 0.26)
const DESK_WOOD: Color = Color(0.68, 0.52, 0.33)
const DARK_WOOD: Color = Color(0.27, 0.2, 0.14)
## 磨石子的石粒顏色（乘在地板顏色上的倍率）
const CHIPS: Array[Vector3] = [
	Vector3(1.45, 1.43, 1.38), Vector3(1.3, 1.27, 1.2), Vector3(0.55, 0.53, 0.52),
	Vector3(0.75, 0.72, 0.68), Vector3(1.05, 0.72, 0.58), Vector3(0.72, 0.9, 0.76),
]

## surface.gdshader 中要插入或替換的位置
const UNIFORM_MARK: String = "void fragment() {"
const DETAIL_MARK: String = "\t// 污漬、水痕、潮濕"
const SHEEN_MARK: String = "sheen * wet * lit.y"

const UNIFORMS: String = """
group_uniforms school;
// 牆裙高度，0 代表這個表面沒有
uniform float dado_height = 0.0;
uniform vec3 upper_color : source_color = vec3(0.9);
uniform vec3 wood_color : source_color = vec3(0.64, 0.45, 0.26);
// 1 代表挑高房間的地板改鋪木頭
uniform float gym_floor = 0.0;
// 打蠟地板整面都有燈的反光
uniform float polish = 0.0;
// 木地板的掃描材質
uniform sampler2D gym_wood_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
group_uniforms;

"""

## 插在接觸陰影之後、污漬之前；此時 color、height、is_wall 已經算好。
const DETAIL: String = """
	if (dado_height > 0.0 && is_wall) {
		float y = world_position.y;
		float soft = fwidth(y) + 0.001;
		bool tall = height > 5.0;
		float top = tall ? 2.0 : dado_height;
		vec3 detail = texture(albedo_texture, plane / tile_meters).rgb * SHADE_GAIN;
		vec3 lower = tint * 0.84;
		if (tall) {
			// 體育館與禮堂：直條木護牆
			float seam = abs(fract(plane.x / 0.15 + 0.5) - 0.5) * 0.15;
			lower = wood_color * (0.85 + 0.25 * hash12(vec2(floor(plane.x / 0.15), 7.0)));
			lower *= mix(0.65, 1.0, smoothstep(0.0, 0.006 + fwidth(plane.x), seam));
		}
		color = detail * mix(lower, upper_color, smoothstep(top - soft, top + soft, y));
		// 牆裙上緣的木條與踢腳
		color = mix(color, wood_color * 0.55, 1.0 - smoothstep(0.03, 0.03 + soft, abs(y - top)));
		color = mix(color, wood_color * 0.35, 1.0 - smoothstep(0.12 - soft, 0.12 + soft, y));
	}
	if (gym_floor > 0.5 && !is_wall && world_normal.y > 0.0 && height > 5.0) {
		vec2 p = world_position.xz;
		float px = fwidth(p.x) + fwidth(p.y);
		color = wood_color * texture(gym_wood_map, p / 1.8).rgb * SHADE_GAIN;
		// 球場線每 16 m 一組，中圈外面多畫了一圈
		vec2 q = mod(p, vec2(16.0)) - 8.0;
		float border = abs(max(abs(q.x) - 6.5, abs(q.y) - 4.5));
		float middle = max(abs(q.x), abs(q.y) - 4.5);
		float ring = min(abs(length(q) - 1.8), abs(length(q) - 2.15));
		float stripe = 1.0 - smoothstep(0.04, 0.04 + px, min(min(border, middle), ring));
		color = mix(color, vec3(0.92, 0.9, 0.82), stripe);
	}

"""

static var _textures: Dictionary = {}
static var _school_shader: Shader


## 蓋掉 RELIEF 的部分值
const SURFACE_FEEL: Dictionary = {
	"wall": {"detail_strength": 0.2, "specular_amount": 0.14, "specular_power": 24.0},
	"floor": {"relief_strength": 0.3, "detail_strength": 0.03, "specular_amount": 0.28, "specular_power": 60.0},
}


## 掃描材質：漆過的灰泥牆、打蠟地面、白漆天花板
const SCANS: Dictionary = {
	"wall": {"name": "plaster", "meters": 2.0, "overlay": 1.0, "rough": 0.5},
	"floor": {"name": "lino", "meters": 1.2, "overlay": 0.6, "normal": 0.6, "rough": 1.0},
	"ceiling": {"name": "stucco", "meters": 0.9, "overlay": 0.7, "rough": 0.2},
}


func environment(zone: Dictionary) -> Environment:
	var result: Environment = super(zone)
	var light: float = zone.get("light", 1.0)
	# 越暗的區域越偏暖橘，像放學後的傍晚
	var dusk: float = clampf((1.0 - light) * 2.0, 0.0, 1.0)
	var haze: Color = _color("wall", Color.GRAY).darkened(0.58 + 0.25 * clampf(1.0 - light, 0.0, 1.0))
	haze = haze.lerp(Color(haze.r * 1.25, haze.g * 0.93, haze.b * 0.72), dusk)
	result.background_color = haze
	result.fog_light_color = haze
	result.ambient_light_color = Color.WHITE.lerp(Color(1.0, 0.77, 0.54), dusk)
	result.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	result.tonemap_white = 4.0
	result.tonemap_exposure = 1.25
	return result


func _build_material(surface: String) -> Material:
	match surface:
		"prop":
			return _surface_material(surface, DESK_WOOD, 0.3)
		"trim":
			return _surface_material(surface, _color("trim", DARK_WOOD), 0.0)
	return super(surface)


func _surface_material(surface: String, color: Color, foot_shade: float) -> ShaderMaterial:
	var pattern: String = PATTERNS.get(surface, "grain")
	var wall: bool = surface == "wall"
	var floor_surface: bool = surface == "floor"
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = shader()
	var params: Dictionary = {
		"albedo_texture": texture(pattern) if TILES.has(pattern) else LookTextures.create(pattern, "%s/%s" % [_id, surface]),
		"tile_meters": TILES.get(pattern, LookTextures.TILE_METERS.get(pattern, 2.0)),
		"tint": color,
		"foot_shade": foot_shade,
		"lamp_strength": 1.1,
		"lamp_spacing": _cell,
		"lamp_height": _height,
		"lamp_off_rate": _dead_rate(),
		"lamp_flicker_rate": float(_theme.get("flicker_rate", 0.0)),
		"lamp_color": _color("light", Color.WHITE),
		"fill_light": 0.45,
		"shadow_tint": Color(0.83, 0.86, 0.79),
		"grime_map": LookTextures.grime("L6/grime"),
		"grime_strength": {"wall": 0.45, "floor": 0.5, "ceiling": 0.55}.get(surface, 0.2),
		"sheen": 0.3 if floor_surface else 0.0,
		"film": 0.7,
		"dado_height": DADO_HEIGHT if wall else 0.0,
		"upper_color": color.lerp(Color(0.94, 0.92, 0.85), 0.78),
		"wood_color": WOOD,
		"gym_wood_map": LookTextures.scan("wood_floor"),
		"gym_floor": 1.0 if floor_surface else 0.0,
		"polish": 0.7 if floor_surface else 0.0,
	}
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result


func _dead_rate() -> float:
	return float(_theme.get("dead_lamp_rate", DEAD_LAMPS))


static func shader() -> Shader:
	if _school_shader == null:
		_school_shader = Shader.new()
		_school_shader.code = school_code(SURFACE_SHADER.code)
	return _school_shader


static func school_code(base: String) -> String:
	var code: String = base.replace(UNIFORM_MARK, UNIFORMS + UNIFORM_MARK)
	code = code.replace(DETAIL_MARK, DETAIL + DETAIL_MARK)
	return code.replace(SHEEN_MARK, "sheen * max(wet, polish) * lit.y")


## 吸頂日光燈：淺淺的白鐵燈座與兩支裸露的燈管。
func _build_lamp() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half: Vector2 = TRAY * 0.5
	var metal: Color = Color(0.7, 0.7, 0.7)
	var side: Color = Color(0.5, 0.5, 0.5)
	_add_bottom(tool, Rect2(-half, TRAY), -TRAY_DEPTH, metal)
	# 由上方俯視逆時針的四個角，側面朝外
	var corners: Array[Vector2] = [Vector2(-half.x, half.y), Vector2(half.x, half.y), Vector2(half.x, -half.y), Vector2(-half.x, -half.y)]
	for i: int in 4:
		var from: Vector2 = corners[i]
		var to: Vector2 = corners[(i + 1) % 4]
		var face: Array[Vector3] = [Vector3(from.x, 0.0, from.y), Vector3(to.x, 0.0, to.y), Vector3(to.x, -TRAY_DEPTH, to.y), Vector3(from.x, -TRAY_DEPTH, from.y)]
		for index: int in [0, 1, 2, 0, 2, 3]:
			_add_point(tool, face[index], side)
	for at: float in [-TUBE_OFFSET, TUBE_OFFSET]:
		_add_bottom(tool, Rect2(-TUBE.x * 0.5, at - TUBE.y * 0.5, TUBE.x, TUBE.y), -TRAY_DEPTH - 0.004, Color.WHITE)
	var mesh: ArrayMesh = tool.commit()
	var lamp: ShaderMaterial = ShaderMaterial.new()
	lamp.shader = LAMP_SHADER
	lamp.set_shader_parameter("light_color", _color("light", Color.WHITE))
	lamp.set_shader_parameter("flicker_rate", float(_theme.get("flicker_rate", 0.0)))
	lamp.set_shader_parameter("lamp_off_rate", _dead_rate())
	lamp.set_shader_parameter("lamp_spacing", _cell)
	lamp.set_shader_parameter("intensity", 1.7)
	mesh.surface_set_material(0, lamp)
	return mesh


## 朝下的矩形，rect 是 xz 平面上的範圍。
func _add_bottom(tool: SurfaceTool, rect: Rect2, y: float, color: Color) -> void:
	var points: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for index: int in [0, 2, 1, 0, 3, 2]:
		_add_point(tool, Vector3(points[index].x, y, points[index].y), color)


func _add_point(tool: SurfaceTool, point: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.set_uv2(Vector2(point.x, point.z))
	tool.add_vertex(point)


static func texture(pattern: String) -> ImageTexture:
	if not _textures.has(pattern):
		_textures[pattern] = build_texture(pattern)
	return _textures[pattern]


## 不經快取；同樣的圖樣永遠得到同樣的像素。格式與 look_textures.gd 相同（明暗倍率 / RANGE）。
static func build_texture(pattern: String) -> ImageTexture:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = ("L6/" + pattern).hash()
	var seed_value: int = ("L6/" + pattern).hash() & 0x7fffffff
	var broad: PackedByteArray = LookTextures._noise(SIZE, seed_value, 0.02)
	var fine: PackedByteArray = LookTextures._noise(SIZE, seed_value + 1, 0.16)
	var pixels: PackedVector3Array = PackedVector3Array()
	pixels.resize(SIZE * SIZE)
	for y: int in SIZE:
		for x: int in SIZE:
			var at: int = y * SIZE + x
			var low: float = broad[at] / 255.0 - 0.5
			var high: float = fine[at] / 255.0 - 0.5
			var factor: float = 1.0
			match pattern:
				"terrazzo":
					factor = 1.0 + low * 0.12 + random.randf_range(-0.04, 0.04)
				"school_plaster":
					factor = 1.0 + low * 0.06
				"school_ceiling":
					factor = _board(x, y) + low * 0.05 + high * 0.03 + random.randf_range(-0.02, 0.02)
			pixels[at] = Vector3.ONE * factor
	if pattern == "terrazzo":
		_add_chips(pixels, random)
	elif pattern == "school_plaster":
		_add_scratches(pixels, random)
	var data: PackedByteArray = PackedByteArray()
	data.resize(SIZE * SIZE * 3)
	for i: int in SIZE * SIZE:
		var stored: Vector3 = pixels[i] / LookTextures.RANGE * 255.0
		data[i * 3] = clampi(roundi(stored.x), 0, 255)
		data[i * 3 + 1] = clampi(roundi(stored.y), 0, 255)
		data[i * 3 + 2] = clampi(roundi(stored.z), 0, 255)
	var image: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## 小石粒，加上每 1.2 m 一條的銅分隔條。
static func _add_chips(pixels: PackedVector3Array, random: RandomNumberGenerator) -> void:
	for i: int in 3200:
		var center: Vector2i = Vector2i(random.randi_range(0, SIZE - 1), random.randi_range(0, SIZE - 1))
		var radius: float = random.randf_range(0.8, 2.6)
		var chip: Vector3 = CHIPS[random.randi_range(0, CHIPS.size() - 1)]
		var reach: int = ceili(radius)
		for dy: int in range(-reach, reach + 1):
			for dx: int in range(-reach, reach + 1):
				if dx * dx + dy * dy <= radius * radius:
					pixels[posmod(center.y + dy, SIZE) * SIZE + posmod(center.x + dx, SIZE)] = chip
	for i: int in SIZE:
		for width: int in 2:
			pixels[width * SIZE + i] = Vector3(1.22, 1.06, 0.72)
			pixels[i * SIZE + width] = Vector3(1.22, 1.06, 0.72)


## 零星的刮痕與鉛筆痕。
static func _add_scratches(pixels: PackedVector3Array, random: RandomNumberGenerator) -> void:
	for i: int in 46:
		var x: int = random.randi_range(0, SIZE - 1)
		var y: int = random.randi_range(0, SIZE - 1)
		var slope: float = random.randf_range(-0.5, 0.5)
		var strength: float = random.randf_range(0.05, 0.14)
		for step: int in random.randi_range(3, 14):
			pixels[posmod(y + roundi(step * slope), SIZE) * SIZE + (x + step) % SIZE] -= Vector3.ONE * strength


## 60 cm 見方的白漆板：細接縫與角落的釘頭。
static func _board(x: int, y: int) -> float:
	var half: int = SIZE / 2
	var lx: int = x % half
	var ly: int = y % half
	if lx < 2 or ly < 2:
		return 0.76
	if lx < 3 or ly < 3:
		return 1.08
	var dx: int = mini(absi(lx - 11), absi(lx - half + 11))
	var dy: int = mini(absi(ly - 11), absi(ly - half + 11))
	return 0.82 if dx * dx + dy * dy <= 3 else 1.0


func _scan(surface: String) -> Dictionary:
	return SCANS.get(surface, {})


func _relief(surface: String) -> Dictionary:
	return super(surface).merged(SURFACE_FEEL.get(surface, {}), true)
