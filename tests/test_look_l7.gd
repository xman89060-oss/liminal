extends RefCounted

const L7Look: GDScript = preload("res://src/visual/looks/l7.gd")
const L7Textures: GDScript = preload("res://src/visual/looks/l7_textures.gd")


func _look() -> LevelLook:
	return LevelLook.create(LevelData.level("L7"))


func test_textures_are_deterministic() -> String:
	for pattern: String in ["wall", "floor"]:
		if L7Textures.build_texture(pattern).get_image().get_data() != L7Textures.build_texture(pattern).get_image().get_data():
			return "%s 兩次產生的像素不同" % pattern
	return ""


## 貼圖往上重複；比它高的房間會在半空中又出現一道牆裙。
func test_wainscot_does_not_repeat_in_tall_rooms() -> String:
	var height: float = LevelData.level("L7")["height"]
	for template: Dictionary in LevelData.rooms("L7"):
		if height * float(template.get("height_scale", 1.0)) > L7Textures.WALL_METERS:
			return "%s 比牆面貼圖高" % template["id"]
	return ""


func test_lower_wall_is_darker_than_upper_wall() -> String:
	var upper: Vector3 = L7Textures.wall_layer(2.0)
	if upper != Vector3.ONE:
		return "上半牆應是原本的牆色"
	for height: float in [0.05, 0.5, 1.05]:
		if L7Textures.wall_layer(height).y >= upper.y:
			return "高度 %.2f 沒有比上半牆暗" % height
	return ""


## 地面倒影與布簾靠改寫共用 shader；共用 shader 改版後插入點若消失要在這裡發現。
func test_injected_shaders_contain_their_code() -> String:
	var floor_code: String = L7Look.shader("floor").code
	if not floor_code.contains("float gloss_reflection(") or not floor_code.contains("color += lamp_color * gloss * gloss_reflection("):
		return "地面倒影沒有插入"
	if not L7Look.shader("prop").code.contains("mesh_band"):
		return "布簾沒有插入"
	if L7Look.shader("wall").code.contains("gloss"):
		return "牆不應有地面倒影"
	return ""


## 通道的錯色牆會在遊玩中建立新的 look，換色不可重新產生貼圖或 shader。
func test_wall_colour_change_reuses_textures() -> String:
	var altered: Dictionary = LevelData.level("L7").duplicate(true)
	altered["theme"]["wall"] = "#336699"
	var other: LevelLook = LevelLook.create(altered)
	var first: ShaderMaterial = _look().material("wall")
	var second: ShaderMaterial = other.material("wall")
	for key: String in ["albedo_texture", "grime_map"]:
		if first.get_shader_parameter(key) != second.get_shader_parameter(key):
			return "%s 沒有共用" % key
	if first.get_shader_parameter("tint") == second.get_shader_parameter("tint"):
		return "顏色沒有改變"
	if (_look().material("floor") as ShaderMaterial).shader != (other.material("floor") as ShaderMaterial).shader:
		return "地面 shader 沒有共用"
	return ""


func test_lamp_faces_down_and_matches_surface_lighting() -> String:
	var look: LevelLook = _look()
	var mesh: Mesh = look.lamp_mesh()
	if mesh.get_surface_count() != 1:
		return "燈具應只有一個 surface"
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if points.size() > 30:
		return "燈具三角形太多"
	for i: int in range(0, points.size(), 3):
		if (points[i + 1] - points[i]).cross(points[i + 2] - points[i]).y <= 0.0:
			return "三角形 %d 沒有朝下" % (i / 3)
	if mesh.get_aabb().end.y > 0.0:
		return "燈具高出天花板"
	var lamp: ShaderMaterial = mesh.surface_get_material(0)
	for surface: String in ["wall", "floor", "ceiling", "pillar", "prop", "trim"]:
		var material: ShaderMaterial = look.material(surface)
		for pair: Array in [["lamp_off_rate", "lamp_off_rate"], ["lamp_flicker_rate", "flicker_rate"], ["lamp_spacing", "lamp_spacing"]]:
			if material.get_shader_parameter(pair[0]) != lamp.get_shader_parameter(pair[1]):
				return "%s 的 %s 與燈面不一致" % [surface, pair[0]]
	return ""


func test_dim_zones_are_darker_and_greener() -> String:
	var look: LevelLook = _look()
	var ward: Environment = look.environment({"light": 1.0})
	var curtains: Environment = look.environment({"light": 0.65})
	if ward.ambient_light_color != Color.WHITE:
		return "病房區應是白光"
	if curtains.ambient_light_color.g <= curtains.ambient_light_color.r:
		return "簾區應偏綠"
	return ""
