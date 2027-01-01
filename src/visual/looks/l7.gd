extends LevelLook
## L7 醫院長廊：下半截漆成灰綠的牆、防撞扶手、打蠟到映出燈影的地磚、明架礦纖天花板、
## 長條日光燈、垂著直摺的病床簾。冷白偏綠，遠端沒入灰暗，走廊像沒有盡頭。

const L7Textures: GDScript = preload("res://src/visual/looks/l7_textures.gd")
const L7Shaders: GDScript = preload("res://src/visual/looks/l7_shaders.gd")

## 病床簾的顏色與家具金屬件（theme 沒有對應的欄位）
const CURTAIN: Color = Color("#a3c2bd")
const STEEL: Color = Color("#8e999b")

## 長條燈具邊長的一半；長邊 1.8 m、短邊 0.6 m，落在天花板 60 cm 的格線上
const FIXTURE_HALF: Vector2 = Vector2(0.9, 0.3)
const FIXTURE_FRAME: float = 0.035
## 熄掉的燈所占比例；theme.dead_lamp_rate 可覆寫
const DEAD_LAMPS: float = 0.06
## 打蠟地面的反光強度
const GLOSS: float = 0.85

static var _shaders: Dictionary = {}


## 蓋掉 RELIEF 的部分值
const SURFACE_FEEL: Dictionary = {
	"wall": {"detail_strength": 0.2, "specular_amount": 0.16, "specular_power": 28.0},
	"floor": {"relief_strength": 0.9, "detail_strength": 0.04, "specular_amount": 0.14, "specular_power": 60.0},
	"trim": {"specular_amount": 0.4, "specular_power": 50.0},
}


## 掃描材質：漆牆、塑膠地磚、礦纖板、布簾
const SCANS: Dictionary = {
	"wall": {"name": "plaster", "meters": 2.0, "overlay": 0.9, "rough": 0.6},
	"floor": {"name": "lino", "meters": 1.2, "overlay": 1.0, "normal": 0.6, "rough": 1.0},
	"ceiling": {"name": "stucco", "meters": 0.9, "overlay": 0.7, "rough": 0.2},
	"prop": {"name": "fabric", "meters": 0.5, "overlay": 0.6, "rough": 0.0},
}


func environment(zone: Dictionary) -> Environment:
	var result: Environment = super(zone)
	var light: float = zone.get("light", 1.0)
	var dim: float = clampf((1.0 - light) * 2.4, 0.0, 1.0)
	# 遠端化成灰綠的暗影，看不出走廊在哪裡結束
	var haze: Color = Color("#4a5b56").lerp(Color("#101a19"), dim)
	result.background_color = haze
	result.fog_light_color = haze
	result.ambient_light_color = Color.WHITE.lerp(Color(0.74, 0.92, 0.86), dim)
	result.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	result.tonemap_white = 4.0
	result.tonemap_exposure = 1.2
	return result


func _build_material(surface: String) -> Material:
	match surface:
		"prop":
			return _surface_material(surface, CURTAIN, 0.25)
		"trim":
			return _surface_material(surface, _color("trim", STEEL), 0.0)
		"water":
			return _build_water()
	return super(surface)


func _surface_material(surface: String, color: Color, foot_shade: float) -> ShaderMaterial:
	var result: ShaderMaterial = ShaderMaterial.new()
	var albedo: Texture2D = LookTextures.create("grain", "L7/%s" % surface)
	var tile_meters: float = LookTextures.TILE_METERS["grain"]
	match surface:
		"wall":
			albedo = L7Textures.texture("wall")
			tile_meters = L7Textures.WALL_METERS
		"floor":
			albedo = L7Textures.texture("floor")
			tile_meters = L7Textures.FLOOR_METERS
		"ceiling":
			albedo = LookTextures.create("ceiling_tiles", "L7/ceiling")
			tile_meters = LookTextures.TILE_METERS["ceiling_tiles"]
	result.shader = shader(surface)
	var params: Dictionary = {
		"albedo_texture": albedo,
		"tile_meters": tile_meters,
		"tint": color,
		"foot_shade": foot_shade,
		"lamp_strength": 1.05,
		"lamp_spacing": _cell,
		"lamp_height": _height,
		"lamp_off_rate": _dead_rate(),
		"lamp_flicker_rate": float(_theme.get("flicker_rate", 0.0)),
		"lamp_color": _color("light", Color.WHITE),
		"fill_light": 0.44,
		"shadow_tint": Color(0.78, 0.9, 0.87),
		"grime_map": LookTextures.grime("L7/grime"),
		# 有人打掃過的髒：牆腳的水痕、天花板漏水的黃印、地上拖不掉的污漬
		"grime_strength": {"wall": 0.28, "floor": 0.4, "ceiling": 0.65}.get(surface, 0.1),
		"sheen": 0.14,
		"film": 0.75,
	}
	if surface == "floor":
		params["gloss"] = GLOSS
		params["gloss_half"] = FIXTURE_HALF
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result


## 地面與布簾在共用表面 shader 上加料，燈光、污漬、接觸陰影都照舊；其他表面直接用共用的。
static func shader(surface: String) -> Shader:
	if surface != "floor" and surface != "prop":
		return SURFACE_SHADER
	if not _shaders.has(surface):
		var code: String = SURFACE_SHADER.code
		if surface == "floor":
			code = code.replace("void fragment() {", L7Shaders.GLOSS_CODE + "\nvoid fragment() {")
			code = code.replace("\tALBEDO = color;", L7Shaders.GLOSS_CALL + "\tALBEDO = color;")
		else:
			code = code.replace("\tALBEDO = color;", L7Shaders.CURTAIN_CALL + "\tALBEDO = color;")
		var made: Shader = Shader.new()
		made.code = code
		_shaders[surface] = made
	return _shaders[surface]


func _dead_rate() -> float:
	return float(_theme.get("dead_lamp_rate", DEAD_LAMPS))


func _build_water() -> ShaderMaterial:
	if not _shaders.has("water"):
		var made: Shader = Shader.new()
		made.code = L7Shaders.WATER_CODE
		_shaders["water"] = made
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = _shaders["water"]
	var params: Dictionary = {
		"lamp_color": _color("light", Color.WHITE),
		"lamp_spacing": _cell,
		"lamp_off_rate": _dead_rate(),
		"flicker_rate": float(_theme.get("flicker_rate", 0.0)),
		"ceiling_height": _height,
		"half_size": FIXTURE_HALF,
	}
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result


## 嵌在天花板上的長條日光燈。
func _build_lamp() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner: Array[Vector2] = _corners(FIXTURE_HALF - Vector2.ONE * FIXTURE_FRAME)
	var outer: Array[Vector2] = _corners(FIXTURE_HALF)
	_add_quad(tool, inner, Color.WHITE)
	for i: int in 4:
		var next: int = (i + 1) % 4
		_add_quad(tool, [outer[i], outer[next], inner[next], inner[i]], Color(0.6, 0.62, 0.62))
	var mesh: ArrayMesh = tool.commit()
	if not _shaders.has("fixture"):
		var made: Shader = Shader.new()
		made.code = L7Shaders.FIXTURE_CODE
		_shaders["fixture"] = made
	var fixture: ShaderMaterial = ShaderMaterial.new()
	fixture.shader = _shaders["fixture"]
	var params: Dictionary = {
		"light_color": _color("light", Color.WHITE),
		"lamp_spacing": _cell,
		"lamp_off_rate": _dead_rate(),
		"flicker_rate": float(_theme.get("flicker_rate", 0.0)),
		"intensity": 1.6,
		"half_size": FIXTURE_HALF,
	}
	for key: String in params:
		fixture.set_shader_parameter(key, params[key])
	mesh.surface_set_material(0, fixture)
	return mesh


func _scan(surface: String) -> Dictionary:
	return SCANS.get(surface, {})


func _relief(surface: String) -> Dictionary:
	return super(surface).merged(SURFACE_FEEL.get(surface, {}), true)
