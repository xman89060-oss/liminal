extends LevelLook
## L4 旅館：暗紅緞紋壁紙與深色護牆板、幾何花紋地毯、石膏線板天花板、銅框吸頂燈與壁燈。
## 牆面的分層（踢腳、護牆板、腰線、天花線板、壁燈）隨房間天花板高度變化，不能只靠重複貼圖，
## 所以在共用的 surface.gdshader 上插入幾段程式（l4_surface.gdshaderinc），燈光與污漬的算法仍只有一份。

const L4Textures: GDScript = preload("res://src/visual/looks/l4_textures.gd")
const L4_LAMP_SHADER: Shader = preload("res://src/visual/looks/l4_lamp.gdshader")

## 插入點。surface.gdshader 改到這幾行時，tests/test_l4_look.gd 會失敗。
const MARK_FUNCTIONS: String = "void fragment() {"
const MARK_ALBEDO: String = "float wet = 0.0;"
const MARK_LIT: String = "color *= shade * occlusion;"
const INSERT_FUNCTIONS: String = "#include \"res://src/visual/looks/l4_surface.gdshaderinc\"\n\n"
const INSERT_ALBEDO: String = "bool l4_frame;\n\tcolor = l4_albedo(color, plane, height, is_wall, world_position, world_normal, l4_frame);\n\tvec3 l4_base = color;\n\t"
const INSERT_LIT: String = "\n\tcolor = l4_sconces(color, l4_base, plane.x, height, is_wall && !l4_frame, world_position, world_normal, TIME);"

const LAMP_SIDES: int = 8
const LAMP_GLASS_RADIUS: float = 0.18
const LAMP_RIM_RADIUS: float = 0.25

static var _surface_shader: Shader


## 掃描材質：緞面布紋、地毯毛圈、石膏顆粒
const SCANS: Dictionary = {
	"wall": {"name": "fabric", "meters": 0.45, "overlay": 0.8, "normal": 0.6, "rough": 0.2},
	"floor": {"name": "carpet", "meters": 0.75, "overlay": 0.9, "rough": 0.0},
	"ceiling": {"name": "stucco", "meters": 1.5, "overlay": 0.6, "normal": 0.6, "rough": 0.2},
}


## 蓋掉 RELIEF 的部分值
const SURFACE_FEEL: Dictionary = {
	"wall": {"relief_strength": 0.7, "detail_strength": 0.12, "specular_amount": 0.12, "specular_power": 12.0},
	"floor": {"relief_strength": 1.2, "detail_strength": 0.55, "specular_amount": 0.0},
	"ceiling": {"relief_strength": 1.0, "detail_strength": 0.06},
	"trim": {"specular_amount": 0.35},
}


func environment(zone: Dictionary) -> Environment:
	var result: Environment = super(zone)
	var light: float = zone.get("light", 1.0)
	# 長廊盡頭沒入暗紅的陰影
	var haze: Color = _color("wall", Color.GRAY).darkened(0.7 + 0.2 * maxf(0.0, 1.0 - light))
	result.background_color = haze
	result.fog_light_color = haze
	result.ambient_light_color = Color.WHITE
	result.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	result.tonemap_white = 4.0
	result.tonemap_exposure = 1.45
	return result


func _build_material(surface: String) -> Material:
	var floor_color: Color = _color("floor", Color(0.4, 0.4, 0.4))
	match surface:
		"prop":
			# 床單與布面
			return _surface_material(surface, _color("ceiling", Color(0.8, 0.8, 0.8)).lerp(floor_color, 0.12), 0.3)
		"trim":
			return _surface_material(surface, _wood().lightened(0.08), 0.0)
	return super(surface)


func _surface_material(surface: String, color: Color, foot_shade: float) -> ShaderMaterial:
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = surface_shader()
	var params: Dictionary = {
		"tint": color,
		"foot_shade": foot_shade,
		"lamp_strength": 1.05,
		"lamp_spacing": _cell,
		"lamp_height": _height,
		"lamp_off_rate": _dead_lamp_rate(),
		"lamp_flicker_rate": float(_theme.get("flicker_rate", 0.0)),
		"lamp_color": _color("light", Color.WHITE),
		"fill_light": 0.36,
		"shadow_tint": Color(0.82, 0.68, 0.64),
		"grime_map": LookTextures.grime("L4/grime"),
		"grime_strength": 0.3,
		"film": 0.8,
		"l4_wood": _wood(),
		"l4_plaster": _color("ceiling", Color(0.8, 0.8, 0.8)),
		"l4_wood_map": LookTextures.scan("wood"),
	}
	match surface:
		"wall":
			params["albedo_texture"] = L4Textures.texture("damask", color)
			params["tile_meters"] = L4Textures.TILES["damask"]
			params["grime_strength"] = 0.6
			params["l4_trimwork"] = 1.0
			params["l4_sconce_strength"] = 2.4
			params["l4_sconce_off_rate"] = float(_theme.get("dead_sconce_rate", 0.14))
		"floor":
			# 地毯是多色花紋，顏色直接畫進貼圖
			params["albedo_texture"] = L4Textures.texture("carpet", color, _color("light", Color.WHITE))
			params["tile_meters"] = L4Textures.TILES["carpet"]
			params["tint"] = Color.WHITE
			params["grime_strength"] = 0.65
		"ceiling":
			params["albedo_texture"] = L4Textures.texture("plaster", color)
			params["tile_meters"] = L4Textures.TILES["plaster"]
			# 共用的天花板污漬會逐塊改變亮度，會切開花飾；漏水痕另外畫
			params["grime_strength"] = 0.0
		"trim":
			params["albedo_texture"] = LookTextures.scan("wood")
			params["tile_meters"] = 1.2
		_:
			params["albedo_texture"] = LookTextures.create("grain", "L4/%s" % surface)
			params["tile_meters"] = LookTextures.TILE_METERS["grain"]
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result


func _build_lamp() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center: Vector3 = Vector3(0, -0.11, 0)
	var brass: Color = Color(0.45, 0.45, 0.45)
	for i: int in LAMP_SIDES:
		var from: Vector2 = Vector2.from_angle(TAU * (i + 0.5) / LAMP_SIDES)
		var to: Vector2 = Vector2.from_angle(TAU * (i + 1.5) / LAMP_SIDES)
		var glass_a: Vector3 = Vector3(from.x * LAMP_GLASS_RADIUS, -0.06, from.y * LAMP_GLASS_RADIUS)
		var glass_b: Vector3 = Vector3(to.x * LAMP_GLASS_RADIUS, -0.06, to.y * LAMP_GLASS_RADIUS)
		var rim_a: Vector3 = Vector3(from.x * LAMP_RIM_RADIUS, -LAMP_DROP, from.y * LAMP_RIM_RADIUS)
		var rim_b: Vector3 = Vector3(to.x * LAMP_RIM_RADIUS, -LAMP_DROP, to.y * LAMP_RIM_RADIUS)
		_add_triangle(tool, center, glass_a, glass_b, Color.WHITE)
		_add_triangle(tool, rim_a, rim_b, glass_b, brass)
		_add_triangle(tool, rim_a, glass_b, glass_a, brass)
	var mesh: ArrayMesh = tool.commit()
	var lamp_material: ShaderMaterial = ShaderMaterial.new()
	lamp_material.shader = L4_LAMP_SHADER
	var params: Dictionary = {
		"light_color": _color("light", Color.WHITE),
		"lamp_spacing": _cell,
		"lamp_off_rate": _dead_lamp_rate(),
		"flicker_rate": float(_theme.get("flicker_rate", 0.0)),
		"intensity": 1.6,
		"glass_radius": LAMP_GLASS_RADIUS,
	}
	for key: String in params:
		lamp_material.set_shader_parameter(key, params[key])
	mesh.surface_set_material(0, lamp_material)
	return mesh


## 依需要調換頂點順序，讓正面朝下。
func _add_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var points: Array[Vector3] = [a, b, c]
	if (b - a).cross(c - a).y < 0.0:
		points = [a, c, b]
	for point: Vector3 in points:
		tool.set_color(color)
		tool.set_normal(Vector3.DOWN)
		tool.set_uv2(Vector2(point.x, point.z))
		tool.add_vertex(point)


func _wood() -> Color:
	return _color("trim", Color("#3a2416"))


func _dead_lamp_rate() -> float:
	return float(_theme.get("dead_lamp_rate", 0.08))


## 共用的表面 shader 加上牆面分層與壁燈。整個程式只建一次。
static func surface_shader() -> Shader:
	if _surface_shader == null:
		var code: String = SURFACE_SHADER.code
		for mark: String in [MARK_FUNCTIONS, MARK_ALBEDO, MARK_LIT]:
			if not mark in code:
				push_error("L4 外觀：surface.gdshader 找不到插入點 %s" % mark)
		code = code.replace(MARK_FUNCTIONS, INSERT_FUNCTIONS + MARK_FUNCTIONS)
		code = code.replace(MARK_ALBEDO, INSERT_ALBEDO + MARK_ALBEDO)
		code = code.replace(MARK_LIT, MARK_LIT + INSERT_LIT)
		_surface_shader = Shader.new()
		_surface_shader.code = code
	return _surface_shader


func _scan(surface: String) -> Dictionary:
	return SCANS.get(surface, {})


func _relief(surface: String) -> Dictionary:
	return super(surface).merged(SURFACE_FEEL.get(surface, {}), true)
