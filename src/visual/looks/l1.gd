extends LevelLook
## L1 混凝土庫：清水模牆與天花板、停車格地坪、警示漆柱腳、裸燈管；冷灰色調，燈與燈之間很暗。
## 停車格、警示漆、天花板樑是在共用表面 shader 上插一段塗裝程式畫出來的，不增加幾何。

## 塗裝程式插在表面 shader 的這一行之前（此時 color 是還沒打光的底色）
const PAINT_ANCHOR: String = "	// 接觸陰影與天花板高度"
const WATER_SHADER: Shader = preload("res://src/visual/looks/l1_water.gdshader")
const PAINT_FLOOR: int = 1
const PAINT_PILLAR: int = 2
const PAINT_CEILING: int = 3

## 清水模一次重複 2.4 m（2×2 片模板），地坪一次重複 4 m（一格伸縮縫）
const FORM_METERS: float = 2.4
const SLAB_METERS: float = 4.0
const TEXTURE_SIZE: int = 256
## theme 沒寫 dead_lamp_rate 時，壞燈的比例
const DEAD_LAMP_RATE: float = 0.22

const TUBE_LENGTH: float = 1.2
const TUBE_WIDTH: float = 0.06
const TUBE_OFFSET: float = 0.065
const HOUSING_HALF: Vector2 = Vector2(0.66, 0.13)
const HOUSING_DEPTH: float = 0.07

const PAINT_UNIFORMS: String = """
uniform int paint_mode = 0;
"""

## 寫在 shader 裡的尺寸以公尺計：車位寬 2.5、深 5，樑與燈都在 5 m 的格子上。
const PAINT_CODE: String = """
	vec3 grain = color / max(tint, vec3(0.05));
	if (paint_mode == 1 && !is_wall) {
		vec2 p = world_position.xz;
		float along = mod(p.y, 10.0);
		float across = abs(mod(p.x + 1.25, 2.5) - 1.25);
		float line = 1.0 - smoothstep(0.045, 0.065, abs(along - 0.06));
		if (along < 5.0) {
			line = max(line, 1.0 - smoothstep(0.045, 0.065, across));
		}
		float wear = smoothstep(0.3, 0.55, texture(grime_map, p / 3.1).r);
		color = mix(color, vec3(0.8, 0.8, 0.74) * mix(vec3(1.0), grain, 0.7), line * (0.25 + 0.6 * wear));
	} else if (paint_mode == 2 && is_wall && world_position.y < 0.9) {
		float phase = fract((plane.x + world_position.y) / 0.45);
		float soft = max(fwidth((plane.x + world_position.y) / 0.45), 0.001);
		float stripe = smoothstep(0.25 - soft, 0.25 + soft, abs(phase - 0.5));
		vec3 paint = mix(vec3(0.09, 0.09, 0.08), vec3(0.82, 0.62, 0.1), stripe);
		float wear = smoothstep(0.28, 0.48, texture(grime_map, vec2(plane.x, world_position.y) / 1.9).r);
		color = mix(color, paint * mix(vec3(1.0), grain, 0.8), 0.35 + 0.6 * wear);
	} else if (paint_mode == 3 && !is_wall && world_normal.y < 0.0) {
		vec2 near = abs(mod(world_position.xz + 2.5, 5.0) - 2.5);
		float beam = min(near.x, near.y);
		if (beam < 0.24) {
			color *= beam > 0.2 ? 0.55 : 1.14;
		} else {
			color *= mix(0.6, 1.0, smoothstep(0.24, 0.7, beam));
		}
		float conduit = min(abs(mod(world_position.z, 10.0) - 3.6), abs(mod(world_position.z, 10.0) - 3.75));
		color *= mix(0.45, 1.0, smoothstep(0.025, 0.04, conduit));
	}

"""

static var _textures: Dictionary = {}
static var _paint_shader: Shader


## 插好塗裝程式的表面 shader。整個程式共用一份，網頁版只需編譯一次。
static func paint_shader() -> Shader:
	if _paint_shader == null:
		var code: String = SURFACE_SHADER.code
		if not code.contains(PAINT_ANCHOR):
			push_error("L1: surface.gdshader 找不到塗裝插入點")
		code = code.replace("void fragment() {", PAINT_UNIFORMS + "\nvoid fragment() {")
		code = code.replace(PAINT_ANCHOR, PAINT_CODE + PAINT_ANCHOR)
		_paint_shader = Shader.new()
		_paint_shader.code = code
	return _paint_shader


## 蓋掉 RELIEF 的部分值
const SURFACE_FEEL: Dictionary = {
	"wall": {"detail_strength": 0.3, "specular_amount": 0.09},
	"floor": {"detail_strength": 0.18, "specular_amount": 0.3, "specular_power": 44.0, "relief_strength": 0.9},
	"ceiling": {"detail_strength": 0.2},
}


func environment(zone: Dictionary) -> Environment:
	var result: Environment = super(zone)
	var light: float = zone.get("light", 1.0)
	# 遠處沒入冷灰的陰影，保留一點空氣感，讓空曠看得出深度
	var haze: Color = (_color("wall", Color.GRAY) * Color(0.9, 0.97, 1.05)).darkened(0.74 + 0.2 * maxf(0.0, 1.0 - light))
	result.background_color = haze
	result.fog_light_color = haze
	result.ambient_light_color = Color.WHITE
	result.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	result.tonemap_white = 4.0
	result.tonemap_exposure = 1.55
	return result


func _build_material(surface: String) -> Material:
	if surface == "water":
		return _build_water()
	var result: Material = super(surface)
	if surface == "pillar":
		var pillar: ShaderMaterial = result
		pillar.shader = paint_shader()
		pillar.set_shader_parameter("paint_mode", PAINT_PILLAR)
	return result


func _surface_material(surface: String, color: Color, foot_shade: float) -> ShaderMaterial:
	var result: ShaderMaterial
	match surface:
		"wall", "floor", "ceiling":
			var slab: bool = surface == "floor"
			result = ShaderMaterial.new()
			result.shader = SURFACE_SHADER if surface == "wall" else paint_shader()
			result.set_shader_parameter("albedo_texture", _concrete("slab" if slab else "form"))
			result.set_shader_parameter("tile_meters", SLAB_METERS if slab else FORM_METERS)
			result.set_shader_parameter("tint", color)
			result.set_shader_parameter("foot_shade", foot_shade)
			if surface != "wall":
				result.set_shader_parameter("paint_mode", PAINT_FLOOR if slab else PAINT_CEILING)
		"prop":
			# 舊烤漆鐵件
			result = super(surface, _color("prop", Color("#66706b")), foot_shade)
		_:
			result = super(surface, _color("trim", Color("#3a3c3b")), foot_shade)
	var params: Dictionary = {
		"lamp_strength": 1.35,
		"lamp_spacing": _cell,
		"lamp_height": _height,
		"lamp_off_rate": _dead_lamp_rate(),
		"lamp_flicker_rate": float(_theme.get("flicker_rate", 0.0)),
		"lamp_color": _color("light", Color.WHITE),
		"fill_light": 0.34,
		"shadow_tint": Color(0.74, 0.8, 0.86),
		"grime_map": LookTextures.grime("L1/grime"),
		"grime_strength": {"prop": 0.35, "trim": 0.35, "ceiling": 0.55}.get(surface, 0.9),
		"sheen": 0.45,
		"film": 0.85,
	}
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result


func _build_water() -> ShaderMaterial:
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = WATER_SHADER
	var params: Dictionary = {
		"water_color": _color("floor", Color.GRAY).darkened(0.8),
		"lamp_color": _color("light", Color.WHITE),
		"lamp_spacing": _cell,
		"lamp_height": _height,
		"lamp_off_rate": _dead_lamp_rate(),
		"lamp_flicker_rate": float(_theme.get("flicker_rate", 0.0)),
	}
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result


func _dead_lamp_rate() -> float:
	return float(_theme.get("dead_lamp_rate", DEAD_LAMP_RATE))


## 裸燈管：扁鐵盒底下兩支燈管。
func _build_lamp() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: float = -LAMP_DROP
	var bottom: float = top - HOUSING_DEPTH
	var half: Vector2 = HOUSING_HALF
	var metal: Color = Color(0.3, 0.31, 0.3)
	var rim: Array[Vector2] = _corners(half)
	_face(tool, [_at(rim[0], bottom), _at(rim[1], bottom), _at(rim[2], bottom), _at(rim[3], bottom)], Vector3.DOWN, metal)
	for i: int in 4:
		var next: int = (i + 1) % 4
		var middle: Vector2 = (rim[i] + rim[next]) * 0.5
		var outward: Vector3 = Vector3(signf(middle.x), 0.0, signf(middle.y))
		_face(tool, [_at(rim[i], top), _at(rim[next], top), _at(rim[next], bottom), _at(rim[i], bottom)], outward, metal.darkened(0.2))
	for offset: float in [-TUBE_OFFSET, TUBE_OFFSET]:
		var tube: Array[Vector2] = _corners(Vector2(TUBE_LENGTH, TUBE_WIDTH) * 0.5)
		var points: Array[Vector3] = []
		for corner: Vector2 in tube:
			points.append(_at(corner + Vector2(0.0, offset), bottom - 0.004))
		_face(tool, points, Vector3.DOWN, Color.WHITE)
	var mesh: ArrayMesh = tool.commit()
	var lamp_material: ShaderMaterial = ShaderMaterial.new()
	lamp_material.shader = LAMP_SHADER
	lamp_material.set_shader_parameter("light_color", _color("light", Color.WHITE))
	lamp_material.set_shader_parameter("flicker_rate", float(_theme.get("flicker_rate", 0.0)))
	lamp_material.set_shader_parameter("lamp_spacing", _cell)
	lamp_material.set_shader_parameter("lamp_off_rate", _dead_lamp_rate())
	lamp_material.set_shader_parameter("intensity", 2.2)
	mesh.surface_set_material(0, lamp_material)
	return mesh


func _at(point: Vector2, y: float) -> Vector3:
	return Vector3(point.x, y, point.y)


## 四個角依序繞一圈；依 outward 決定三角形方向（Godot 以順時針為正面）。
func _face(tool: SurfaceTool, points: Array, outward: Vector3, color: Color) -> void:
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	if (points[1] - points[0]).cross(points[2] - points[0]).dot(outward) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for index: int in order:
		var point: Vector3 = points[index]
		tool.set_color(color)
		tool.set_normal(outward)
		tool.set_uv2(Vector2(point.x, point.z))
		tool.add_vertex(point)


## 混凝土貼圖，格式與 look_textures.gd 相同（存明暗倍率 / RANGE）。固定種子，整個程式共用。
static func _concrete(kind: String) -> ImageTexture:
	if _textures.has(kind):
		return _textures[kind]
	var seed_value: int = ("L1/" + kind).hash() & 0x7fffffff
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var broad: PackedByteArray = _noise(seed_value, 0.016)
	var fine: PackedByteArray = _noise(seed_value + 1, 0.13)
	var cracks: PackedByteArray = _noise(seed_value + 2, 0.011)
	var data: PackedByteArray = PackedByteArray()
	data.resize(TEXTURE_SIZE * TEXTURE_SIZE * 3)
	var at: int = 0
	for y: int in TEXTURE_SIZE:
		for x: int in TEXTURE_SIZE:
			var low: float = broad[at] / 255.0 - 0.5
			var high: float = fine[at] / 255.0 - 0.5
			var factor: float = 1.0 + random.randf_range(-0.035, 0.035)
			if kind == "form":
				factor += low * 0.3 + high * 0.1 + _formwork(x, y) - 1.0
			else:
				factor += low * 0.34 + high * 0.2
				# 裂縫只出現在斑駁較深的地方
				if absi(cracks[at] - 128) <= 1 and low < 0.02:
					factor -= 0.28
				if x == 0 or y == 0:
					factor = 0.55
			# 氣泡孔與骨材斑點
			var speck: float = random.randf()
			if speck < 0.006:
				factor -= 0.28
			elif speck > 0.996:
				factor += 0.2
			var warm: float = maxf(0.0, -low) * 0.3
			var stored: float = factor / LookTextures.RANGE * 255.0
			data[at * 3] = clampi(roundi(stored), 0, 255)
			data[at * 3 + 1] = clampi(roundi(stored * (1.0 - warm * 0.12)), 0, 255)
			data[at * 3 + 2] = clampi(roundi(stored * (1.0 - warm * 0.4)), 0, 255)
			at += 1
	var image: Image = Image.create_from_data(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	_textures[kind] = ImageTexture.create_from_image(image)
	return _textures[kind]


## 清水模：每片模板深淺略有不同，接縫一暗一亮，每片四個拉桿孔。
static func _formwork(x: int, y: int) -> float:
	var half: int = TEXTURE_SIZE / 2
	var lx: int = x % half
	var ly: int = y % half
	var tones: Array[float] = [1.0, 0.94, 0.97, 1.05]
	var factor: float = tones[(x / half) + (y / half) * 2]
	if lx == 0 or ly == 0:
		return 0.66
	if lx == 1 or ly == 1:
		return factor + 0.09
	var dx: int = mini(absi(lx - 24), absi(lx - (half - 24)))
	var dy: int = mini(absi(ly - 24), absi(ly - (half - 24)))
	var distance: int = dx * dx + dy * dy
	if distance <= 5:
		return 0.66
	if distance <= 10:
		return factor - 0.06
	return factor


static func _noise(seed_value: int, frequency: float) -> PackedByteArray:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	var image: Image = noise.get_seamless_image(TEXTURE_SIZE, TEXTURE_SIZE)
	image.convert(Image.FORMAT_L8)
	return image.get_data()


func _relief(surface: String) -> Dictionary:
	return super(surface).merged(SURFACE_FEEL.get(surface, {}), true)
