extends RefCounted
## 房間的固定物：模板 `params.fixture` 指定種類（steps、slide、light_shaft），尺寸也寫在 params。
## 佔地由 WallBoxes.obstacles() 帶出去（落點與接觸陰影），碰撞與外觀由 RoomBuilder 加進 chunk。

const Fixture: GDScript = preload("res://src/build3d/fixtures/fixture.gd")
const Steps: GDScript = preload("res://src/build3d/fixtures/steps.gd")
const Slide: GDScript = preload("res://src/build3d/fixtures/slide.gd")
const LightShaft: GDScript = preload("res://src/build3d/fixtures/light_shaft.gd")
const INSIDE_SHADER: Shader = preload("res://src/build3d/fixtures/slide_inside.gdshader")
const BEAM_SHADER: Shader = preload("res://src/build3d/fixtures/light_beam.gdshader")
const GLOW_SHADER: Shader = preload("res://src/build3d/fixtures/light_glow.gdshader")
const PIT_SHADER: Shader = preload("res://src/build3d/fixtures/pit.gdshader")

## WallBoxes 用這個名稱標記佔地方塊；它們不畫出來，也不直接當碰撞
const FOOTPRINT: String = "fixture"
const SLIDE_COLOR: String = "#d98a55"


static func kind(room: ChunkPlan.PlacedRoom) -> String:
	return str(room.template.get("params", {}).get("fixture", ""))


## 這種房間的天花板由固定物自己畫。
static func replaces_ceiling(room: ChunkPlan.PlacedRoom) -> bool:
	return kind(room) == "light_shaft"


static func shape(plan: ChunkPlan, level: Dictionary) -> Fixture:
	var fixture: Fixture = Fixture.new()
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		match kind(room):
			"steps":
				Steps.shape(fixture, room, level)
			"slide":
				Slide.shape(fixture, room, level)
	return fixture


## 整個 chunk 的固定物外觀，同材質合併；沒有時回傳 null。
static func build(plan: ChunkPlan, level: Dictionary, look: LevelLook, occlusion: ImageTexture) -> MeshInstance3D:
	var mesher: ChunkMesher = ChunkMesher.new()
	var color: String = SLIDE_COLOR
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		match kind(room):
			"steps":
				Steps.draw(mesher, room, level)
			"slide":
				Slide.draw(mesher, room, level)
				color = str(room.template["params"].get("color", SLIDE_COLOR))
			"light_shaft":
				LightShaft.draw(mesher, room, level)
	if mesher.surfaces.is_empty():
		return null
	var materials: Dictionary = {}
	var side: float = MapGenerator.SIZE * float(level["cell_size"])
	for surface: String in mesher.surfaces:
		materials[surface] = _material(surface, look, Color.from_string(color, Color.ORANGE))
		var shaded: ShaderMaterial = materials[surface] as ShaderMaterial
		if shaded != null and shaded.shader == LevelLook.SURFACE_SHADER:
			shaded.set_shader_parameter("occlusion_map", occlusion)
			shaded.set_shader_parameter("occlusion_size", side)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "Fixtures"
	instance.mesh = mesher.mesh(look, materials)
	return instance


static func _material(surface: String, look: LevelLook, slide_color: Color) -> Material:
	match surface:
		"water":
			return look.material("water")
		"inside":
			return _shader(INSIDE_SHADER, {"color": slide_color})
		"beam":
			# 排在水面與上面兩層之後畫
			return _shader(BEAM_SHADER, {"noise_map": LevelLook.LookTextures.grime("L3/beam")}, 3)
		"glow":
			return _shader(GLOW_SHADER, {}, 2)
		"pit":
			# 在水面之下，要先畫
			return _shader(PIT_SHADER, {}, -1)
		"shade":
			# 水面上的那層，在水面之後畫
			return _shader(PIT_SHADER, {"density": 0.6, "core": 0.35}, 1)
		"oculus":
			var sky: StandardMaterial3D = StandardMaterial3D.new()
			sky.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sky.albedo_color = Color("#ffefc4")
			sky.disable_fog = true
			return sky
		"steel":
			return _surface(look, "prop", {"tint": Color("#c3cbce"), "specular_amount": 0.9, "specular_power": 80.0})
		"slide":
			return _surface(look, "prop", {"tint": slide_color, "specular_amount": 0.5, "specular_power": 60.0})
		"rim":
			return _surface(look, "trim", {"tint": Color("#1f4a54")})
		"ceiling_dim":
			return _surface(look, "ceiling", {"tint": Color("#121d21"), "lamp_strength": 0.2, "grime_strength": 0.0})
		_:
			return _surface(look, surface, {})


## 以世界外觀的材質為底。固定物本身在佔地範圍裡，不能吃自己的接觸陰影。
static func _surface(look: LevelLook, base: String, params: Dictionary) -> Material:
	var result: Material = look.material(base).duplicate()
	var shaded: ShaderMaterial = result as ShaderMaterial
	if shaded != null:
		shaded.set_shader_parameter("occlusion_strength", 0.0)
		for key: String in params:
			shaded.set_shader_parameter(key, params[key])
	return result


static func _shader(shader: Shader, params: Dictionary, priority: int = 0) -> ShaderMaterial:
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = shader
	result.render_priority = priority
	for key: String in params:
		result.set_shader_parameter(key, params[key])
	return result
