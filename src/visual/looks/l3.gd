extends LevelLook
## L3 泳池：滿鋪的釉面磁磚、方形天光、幾乎靜止的水。乾淨、明亮、安靜得不對勁。

## 貼圖是 8×8 片磁磚，各表面用不同的涵蓋公尺數得到不同片尺寸
const TILES_PER_SIDE: int = 8
const TILE_PIXELS: int = 128
const GROUT_PIXELS: int = 5
## 釉面圓角的寬度
const BEVEL_PIXELS: int = 6
const GROUT_SHADE: float = 0.72
## surface -> 貼圖一次重複涵蓋的公尺數（片邊長 15、20、30、10 公分）
const TILE_METERS: Dictionary = {"wall": 1.2, "floor": 1.6, "ceiling": 2.4, "trim": 0.8}
const SKYLIGHT_HALF: float = 0.9
const SKYLIGHT_FRAME: float = 0.1

const SKYLIGHT_CODE: String = """
shader_type spatial;
render_mode unshaded;

uniform vec3 light_color : source_color = vec3(1.0);
uniform vec3 sky_color : source_color = vec3(1.0);
uniform float half_size = 0.9;
uniform float intensity = 1.0;

varying vec2 panel;

void vertex() {
	panel = UV2;
}

void fragment() {
	if (COLOR.r > 0.9) {
		// 中央白得過曝，四周透出一點天色；沒有太陽，也看不到外面
		float edge = max(abs(panel.x), abs(panel.y)) / half_size;
		vec3 sky = mix(light_color, sky_color, smoothstep(0.35, 1.0, edge)) * intensity;
		float bar = 1.0 - smoothstep(0.012, 0.022, min(abs(panel.x), abs(panel.y)));
		ALBEDO = mix(sky, light_color * 0.8, bar);
	} else {
		ALBEDO = COLOR.rgb * light_color;
	}
}
"""

## 水面高度就是水深（地板在 y = 0），由此推算視線穿過水的距離與池底位置。
const WATER_CODE: String = """
shader_type spatial;
render_mode blend_mix, diffuse_lambert, specular_disabled;

uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform vec3 shallow_color : source_color = vec3(0.4, 0.75, 0.75);
uniform vec3 deep_color : source_color = vec3(0.05, 0.35, 0.42);
uniform vec3 mirror_color : source_color = vec3(0.7);
uniform vec3 lamp_color : source_color = vec3(1.0);
uniform float lamp_spacing = 5.0;
uniform float lamp_half = 0.9;
uniform float ceiling_height = 4.0;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// 兩層雜訊相等之處連成網狀的光紋
float caustic(vec2 p, float time) {
	float a = texture(noise_map, p / 5.0 + vec2(time, time * 0.6)).r;
	float b = texture(noise_map, p / 3.7 - vec2(time * 0.7, time) + 0.37).r;
	return pow(1.0 - min(abs(a - b) * 4.0, 1.0), 6.0);
}

void fragment() {
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_position);
	float depth = max(world_position.y, 0.02);
	if (abs(world_normal.y) < 0.5) {
		ALBEDO = mix(shallow_color, deep_color, 0.4);
		ALPHA = 0.55;
	} else {
		// 幾乎完全靜止：只有極緩、極小的起伏讓倒影微微晃動
		vec2 p = world_position.xz;
		float t = TIME * 0.25;
		vec2 slope = vec2(
			sin(p.x * 1.3 + p.y * 0.7 + t) + 0.6 * sin(p.y * 2.9 - t * 1.4),
			sin(p.y * 1.1 - p.x * 0.9 + t * 0.8) + 0.6 * sin(p.x * 3.3 + t * 1.1)) * 0.0055;
		vec3 normal = normalize(vec3(slope.x, 1.0, slope.y));

		float facing = clamp(dot(view, normal), 0.0, 1.0);
		float fresnel = 0.03 + 0.97 * pow(1.0 - facing, 4.0);
		float path = depth / max(view.y, 0.12);
		float absorb = 1.0 - exp(-path * 0.42);
		vec3 body = mix(shallow_color, deep_color, 1.0 - exp(-path * 0.3));

		vec3 refracted = refract(-view, normal, 0.75);
		vec2 bottom = p + refracted.xz * depth / max(-refracted.y, 0.2);
		float light = caustic(bottom, TIME * 0.006) * (0.13 + 0.07 * min(depth, 1.0)) * (1.0 - fresnel);

		// 天光的倒影：反射視線與天花板高度的交點落在燈面內就亮起
		vec3 mirrored = reflect(-view, normal);
		float travel = (ceiling_height - depth) / max(mirrored.y, 0.03);
		vec2 hit = p + mirrored.xz * travel;
		vec2 d = abs(hit - (floor(hit / lamp_spacing) + 0.5) * lamp_spacing);
		float soft = 0.07 + travel * 0.012;
		float lamp = 1.0 - smoothstep(lamp_half - soft, lamp_half + soft, max(d.x, d.y));
		lamp *= exp(-travel / 30.0) * clamp(fresnel * 2.2, 0.14, 0.75);

		float alpha = clamp(1.0 - (1.0 - absorb) * (1.0 - fresnel) + light + lamp, 0.02, 1.0);
		vec3 surface = body * absorb * (1.0 - fresnel) + mirror_color * fresnel + vec3(0.9, 1.0, 1.0) * light;
		ALBEDO = surface / alpha;
		EMISSION = lamp_color * lamp * 1.25 / alpha;
		ALPHA = alpha;
	}
	ROUGHNESS = 1.0;
}
"""

static var _tiles: ImageTexture
static var _plain: ImageTexture
static var _skylight_shader: Shader
static var _water_shader: Shader


## 掃描材質疊在磁磚上：釉面的輕微起伏與砂漿顆粒
const SCANS: Dictionary = {
	"wall": {"name": "stucco", "meters": 1.2, "overlay": 0.25, "normal": 0.15, "rough": 0.3},
	"floor": {"name": "stucco", "meters": 1.6, "overlay": 0.35, "normal": 0.2, "rough": 0.4},
	"ceiling": {"name": "stucco", "meters": 2.4, "overlay": 0.25, "normal": 0.15, "rough": 0.3},
}


## 蓋掉 RELIEF 的部分值
const SURFACE_FEEL: Dictionary = {
	"wall": {"relief_strength": 2.8, "detail_strength": 0.02, "specular_amount": 0.18, "specular_power": 60.0, "specular_variation": 0.15},
	"floor": {"relief_strength": 2.8, "detail_strength": 0.05, "specular_amount": 0.25, "specular_power": 90.0, "specular_variation": 0.15},
	"ceiling": {"relief_strength": 2.5, "detail_strength": 0.04, "specular_amount": 0.1, "specular_power": 60.0, "specular_variation": 0.15},
}


func environment(zone: Dictionary) -> Environment:
	var result: Environment = super(zone)
	var light: float = zone.get("light", 1.0)
	var dusk: float = clampf((1.0 - light) * 2.0, 0.0, 1.0)
	# 遠處化成一片淡青的水氣；夜池則沉進深藍
	var haze: Color = Color("#b4ced1").lerp(Color("#0b1d2b"), dusk).darkened(clampf((1.0 - light) * 0.4, 0.0, 0.5))
	result.background_color = haze
	result.fog_light_color = haze
	result.ambient_light_color = Color.WHITE.lerp(Color(0.55, 0.75, 1.0), dusk)
	result.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	result.tonemap_white = 4.0
	result.tonemap_exposure = 1.25
	return result


## 灰階的磁磚貼圖（存「明暗倍率 / LookTextures.RANGE」），同樣的像素每次都一樣。
static func tile_image() -> Image:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = "L3/tiles".hash()
	var size: int = TILES_PER_SIDE * TILE_PIXELS
	var image: Image = Image.create(size, size, false, Image.FORMAT_RGB8)
	image.fill(_shade(GROUT_SHADE))
	var face: int = TILE_PIXELS - GROUT_PIXELS
	for row: int in TILES_PER_SIDE:
		for column: int in TILES_PER_SIDE:
			var at: Vector2i = Vector2i(column, row) * TILE_PIXELS + Vector2i(GROUT_PIXELS, GROUT_PIXELS)
			var base: float = 1.0 + random.randf_range(-0.025, 0.02)
			image.fill_rect(Rect2i(at, Vector2i(face, face)), _shade(base))
			# 釉面的圓角：一圈一圈漸層，上、左受光，下、右有陰影
			for step: int in BEVEL_PIXELS:
				var fade: float = 1.0 - float(step) / BEVEL_PIXELS
				var inner: int = face - step * 2
				var corner: Vector2i = at + Vector2i(step, step)
				image.fill_rect(Rect2i(corner, Vector2i(inner, 1)), _shade(base + 0.09 * fade))
				image.fill_rect(Rect2i(corner, Vector2i(1, inner)), _shade(base + 0.06 * fade))
				image.fill_rect(Rect2i(corner + Vector2i(0, inner - 1), Vector2i(inner, 1)), _shade(base - 0.12 * fade))
				image.fill_rect(Rect2i(corner + Vector2i(inner - 1, 0), Vector2i(1, inner)), _shade(base - 0.08 * fade))
	image.generate_mipmaps()
	return image


static func _shade(factor: float) -> Color:
	var value: float = factor / LookTextures.RANGE
	return Color(value, value, value)


static func _texture(tiled: bool) -> ImageTexture:
	if tiled:
		if _tiles == null:
			_tiles = ImageTexture.create_from_image(tile_image())
		return _tiles
	if _plain == null:
		var image: Image = Image.create(4, 4, false, Image.FORMAT_RGB8)
		image.fill(_shade(1.0))
		_plain = ImageTexture.create_from_image(image)
	return _plain


func _build_material(surface: String) -> Material:
	match surface:
		"water":
			return _build_water()
		"trim":
			return _surface_material(surface, _color("trim", Color("#5f9ea5")), 0.0)
		_:
			return super(surface)


## 沒有磁磚尺寸的表面（prop）是光滑的塑料。
func _surface_material(surface: String, color: Color, foot_shade: float) -> ShaderMaterial:
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = SURFACE_SHADER
	var params: Dictionary = {
		"albedo_texture": _texture(TILE_METERS.has(surface)),
		"tile_meters": TILE_METERS.get(surface, 1.0),
		"tint": color,
		"foot_shade": foot_shade * 0.6,
		"occlusion_strength": 0.45,
		"lamp_strength": 0.95,
		"lamp_spacing": _cell,
		"lamp_height": _height,
		"lamp_color": _color("light", Color.WHITE),
		"fill_light": 0.54,
		"shadow_tint": Color(0.76, 0.9, 0.93),
		"grime_map": LookTextures.grime("L3/grime"),
		# 只留地上的積水與牆面很淡的深淺，天花板保持全白
		"grime_strength": {"floor": 0.22, "wall": 0.1}.get(surface, 0.0),
		"sheen": 0.4,
		"film": 0.4,
	}
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result


func _build_water() -> ShaderMaterial:
	if _water_shader == null:
		_water_shader = Shader.new()
		_water_shader.code = WATER_CODE
	var floor_color: Color = _color("floor", Color("#a9cfd0"))
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = _water_shader
	var params: Dictionary = {
		"noise_map": LookTextures.grime("L3/caustic"),
		"shallow_color": floor_color.lerp(Color("#3fb8b4"), 0.6),
		"deep_color": Color("#0c5560"),
		# 掠角時映出的是上半部的牆與天花板，比天花板本身暗
		"mirror_color": _color("wall", Color("#dfe9e8")).lerp(floor_color, 0.5).darkened(0.18),
		"lamp_color": _color("light", Color.WHITE),
		"lamp_spacing": _cell,
		"lamp_half": SKYLIGHT_HALF,
		"ceiling_height": _height,
	}
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result


## 嵌在天花板上的方形天光。
func _build_lamp() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var panel: Array[Vector2] = _corners(Vector2.ONE * SKYLIGHT_HALF)
	var frame: Array[Vector2] = _corners(Vector2.ONE * (SKYLIGHT_HALF + SKYLIGHT_FRAME))
	_add_quad(tool, panel, Color.WHITE)
	for i: int in 4:
		var next: int = (i + 1) % 4
		_add_quad(tool, [frame[i], frame[next], panel[next], panel[i]], Color(0.72, 0.76, 0.77))
	var mesh: ArrayMesh = tool.commit()
	if _skylight_shader == null:
		_skylight_shader = Shader.new()
		_skylight_shader.code = SKYLIGHT_CODE
	var skylight: ShaderMaterial = ShaderMaterial.new()
	skylight.shader = _skylight_shader
	skylight.set_shader_parameter("light_color", _color("light", Color.WHITE))
	skylight.set_shader_parameter("sky_color", Color("#bfe3ff"))
	skylight.set_shader_parameter("half_size", SKYLIGHT_HALF)
	skylight.set_shader_parameter("intensity", 1.6)
	mesh.surface_set_material(0, skylight)
	return mesh


func _scan(surface: String) -> Dictionary:
	return SCANS.get(surface, {})


func _relief(surface: String) -> Dictionary:
	return super(surface).merged(SURFACE_FEEL.get(surface, {}), true)
