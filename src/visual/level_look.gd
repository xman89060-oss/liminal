class_name LevelLook
extends RefCounted
## 一個世界的外觀：程序材質、頂燈、環境光與霧。顏色與數值取自 level.theme。
## 專屬外觀放在 looks/<id 小寫>.gd，繼承本類別並覆寫需要的方法；沒有檔案就用預設。
## 首次建立材質要數十毫秒（手機更久），請在載入時先建立，並重用同一個實例。

const LookTextures: GDScript = preload("res://src/visual/look_textures.gd")
const SURFACE_SHADER: Shader = preload("res://src/visual/surface.gdshader")
const LAMP_SHADER: Shader = preload("res://src/visual/lamp.gdshader")

const LAMP_SIZE: Vector2 = Vector2(1.2, 0.6)
const LAMP_FRAME: float = 0.06
const LAMP_DROP: float = 0.01

## 霧完全蓋住遠景的距離 = FOG_REACH / theme.fog_density。
## 相機距離（GameWorld.view_distance）由它推算。
const FOG_REACH: float = 2.2
## 這個比例的距離以內完全沒有霧，所在的房間保持清楚
const FOG_NEAR: float = 0.12
## 明亮區域的霧留一點點縫，遠處燈光隱約可見；暗區完全蓋掉
const FOG_MAX_BRIGHT: float = 0.97

## surface -> 凹凸與光澤的 shader 參數（relief.gdshaderinc）
const RELIEF: Dictionary = {
	"wall": {"relief_strength": 1.6, "detail_strength": 0.2, "specular_amount": 0.06, "specular_power": 18.0},
	"floor": {"relief_strength": 2.0, "detail_strength": 0.4, "specular_amount": 0.1, "specular_power": 30.0},
	"ceiling": {"relief_strength": 1.4, "detail_strength": 0.1, "specular_amount": 0.02, "specular_power": 12.0},
	"prop": {"detail_strength": 0.15, "specular_amount": 0.2, "specular_power": 36.0, "object_light": 1.0},
	"trim": {"detail_strength": 0.15, "specular_amount": 0.25, "specular_power": 36.0, "object_light": 1.0},
}

var _id: String
var _theme: Dictionary
var _cell: float = 4.0
var _height: float = 2.8
var _materials: Dictionary = {}
var _lamp: ArrayMesh


static func create(level: Dictionary) -> LevelLook:
	var id: String = level.get("id", "")
	var path: String = "res://src/visual/looks/%s.gd" % id.to_lower()
	var look: LevelLook = load(path).new() if ResourceLoader.exists(path) else LevelLook.new()
	look._id = id
	look._theme = level.get("theme", {})
	look._cell = level.get("cell_size", look._cell)
	look._height = level.get("height", look._height)
	return look


## surface：wall、floor、ceiling、pillar、prop、trim、water。同名回傳同一實例。
func material(surface: String) -> Material:
	if not _materials.has(surface):
		var built: Material = _build_material(surface)
		var shaded: ShaderMaterial = built as ShaderMaterial
		var relief: Dictionary = _relief(surface)
		if shaded != null and not relief.is_empty():
			shaded.set_shader_parameter("detail_map", LookTextures.detail())
			for key: String in relief:
				shaded.set_shader_parameter(key, relief[key])
		if shaded != null:
			_apply_scan(shaded, _scan(surface))
		_materials[surface] = built
	return _materials[surface]


## 依區域亮度產生環境。每次回傳新實例，呼叫端可以直接修改以做過渡。
func environment(zone: Dictionary) -> Environment:
	var light: float = zone.get("light", 1.0)
	var light_color: Color = _color("light", Color.WHITE)
	var fog: Color = _color("wall", Color.GRAY).lerp(light_color, 0.25)
	fog = fog.darkened(clampf(1.0 - light * 0.85, 0.1, 0.8))
	var result: Environment = Environment.new()
	result.background_mode = Environment.BG_COLOR
	result.background_color = fog
	result.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	result.ambient_light_color = light_color.lerp(Color.WHITE, 0.5)
	result.ambient_light_energy = float(_theme.get("light_energy", 1.0)) * light
	result.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	result.fog_enabled = true
	result.fog_light_color = fog
	# 用距離霧：近處清楚，遠處漸漸沒入底色。距離整個世界固定，區域之間只差濃度
	var reach: float = FOG_REACH / maxf(float(_theme.get("fog_density", 0.015)), 0.001)
	result.fog_mode = Environment.FOG_MODE_DEPTH
	result.fog_depth_begin = reach * FOG_NEAR
	result.fog_depth_end = reach
	result.fog_depth_curve = 1.0
	result.fog_density = lerpf(FOG_MAX_BRIGHT, 1.0, clampf((1.0 - light) * 2.0, 0.0, 1.0))
	return result


## 單一頂燈。原點是天花板貼附點，燈面在其下方、朝下。
func lamp_mesh() -> Mesh:
	if _lamp == null:
		_lamp = _build_lamp()
	return _lamp


## 表面使用的貼圖圖樣（見 look_textures.gd）。預設只用 theme 顏色加細顆粒。
func _pattern(_surface: String) -> String:
	return "grain"


## 表面要疊的掃描材質：name（assets/textures/ 的檔名）、meters（一次重複的公尺數）、
## overlay（明暗色差）、normal（凹凸）、rough（反光不均）。空字典代表不用。
func _scan(_surface: String) -> Dictionary:
	return {}


func _apply_scan(material: ShaderMaterial, scan: Dictionary) -> void:
	if scan.is_empty():
		return
	var params: Dictionary = {
		"overlay_map": LookTextures.scan(scan["name"]),
		"surface_map": LookTextures.scan_surface(scan["name"]),
		"map_meters": scan["meters"],
		"overlay": scan.get("overlay", 0.0),
		"map_normal": scan.get("normal", 1.0),
		"map_rough": scan.get("rough", 0.5),
	}
	# 掃描法線取代程序產生的細顆粒
	if params["map_normal"] > 0.0:
		params["detail_strength"] = 0.0
	for key: String in params:
		material.set_shader_parameter(key, params[key])


## 覆寫時以 RELIEF 為底，只改需要的值。
func _relief(surface: String) -> Dictionary:
	return RELIEF.get(surface, {})


func _color(key: String, fallback: Color) -> Color:
	return Color.from_string(str(_theme.get(key, "")), fallback)


func _build_material(surface: String) -> Material:
	var wall: Color = _color("wall", Color(0.6, 0.6, 0.6))
	var floor_color: Color = _color("floor", Color(0.4, 0.4, 0.4))
	var ceiling: Color = _color("ceiling", Color(0.8, 0.8, 0.8))
	match surface:
		"floor":
			return _surface_material(surface, floor_color, 0.0)
		"ceiling":
			return _surface_material(surface, ceiling, 0.0)
		"trim":
			return _surface_material(surface, _color("trim", wall.darkened(0.45)), 0.0)
		"prop":
			return _surface_material(surface, floor_color.lerp(ceiling, 0.35), 0.3)
		"water":
			var water: StandardMaterial3D = StandardMaterial3D.new()
			water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			water.albedo_color = Color(floor_color.darkened(0.15), 0.55)
			water.roughness = 0.1
			return water
		"wall":
			return _surface_material(surface, wall, 0.3)
		"pillar":
			# 與牆完全相同，共用貼圖省下產生時間
			return material("wall").duplicate()
		_:
			push_warning("LevelLook: 未知 surface %s" % surface)
			return material("wall")


func _surface_material(surface: String, color: Color, foot_shade: float) -> ShaderMaterial:
	var pattern: String = _pattern(surface)
	var result: ShaderMaterial = ShaderMaterial.new()
	result.shader = SURFACE_SHADER
	result.set_shader_parameter("albedo_texture", LookTextures.create(pattern, "%s/%s" % [_id, surface]))
	result.set_shader_parameter("tint", color)
	result.set_shader_parameter("tile_meters", LookTextures.TILE_METERS.get(pattern, 2.0))
	result.set_shader_parameter("foot_shade", foot_shade)
	return result


func _build_lamp() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner: Vector2 = LAMP_SIZE * 0.5 - Vector2(LAMP_FRAME, LAMP_FRAME)
	var outer: Vector2 = LAMP_SIZE * 0.5
	var panel: Array[Vector2] = _corners(inner)
	var frame: Array[Vector2] = _corners(outer)
	_add_quad(tool, panel, Color.WHITE)
	for i: int in 4:
		var next: int = (i + 1) % 4
		_add_quad(tool, [frame[i], frame[next], panel[next], panel[i]], Color(0.45, 0.45, 0.45))
	var mesh: ArrayMesh = tool.commit()
	var lamp_material: ShaderMaterial = ShaderMaterial.new()
	lamp_material.shader = LAMP_SHADER
	lamp_material.set_shader_parameter("light_color", _color("light", Color.WHITE))
	lamp_material.set_shader_parameter("flicker_rate", float(_theme.get("flicker_rate", 0.0)))
	lamp_material.set_shader_parameter("lamp_spacing", _cell)
	mesh.surface_set_material(0, lamp_material)
	return mesh


func _corners(half: Vector2) -> Array[Vector2]:
	return [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]


## points 是由下往上看順時針的 xz 座標（Godot 的正面）。
func _add_quad(tool: SurfaceTool, points: Array, color: Color) -> void:
	for index: int in [0, 2, 1, 0, 3, 2]:
		var point: Vector2 = points[index]
		tool.set_color(color)
		tool.set_normal(Vector3.DOWN)
		tool.set_uv2(point)
		tool.add_vertex(Vector3(point.x, -LAMP_DROP, point.y))
