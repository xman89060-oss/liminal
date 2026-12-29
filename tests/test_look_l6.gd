extends RefCounted

const L6Look: GDScript = preload("res://src/visual/looks/l6.gd")
const SURFACE_SHADER: Shader = preload("res://src/visual/surface.gdshader")


func _look() -> LevelLook:
	return LevelLook.create(LevelData.level("L6"))


## 牆裙與木地板靠這三個位置插進共用 shader；shader 改動後這裡要先失敗。
func test_shader_insert_points_exist_once() -> String:
	for mark: String in [L6Look.UNIFORM_MARK, L6Look.DETAIL_MARK, L6Look.SHEEN_MARK]:
		if SURFACE_SHADER.code.count(mark) != 1:
			return "surface.gdshader 的「%s」應剛好出現一次" % mark.strip_edges()
	var code: String = L6Look.school_code(SURFACE_SHADER.code)
	for added: String in ["uniform float dado_height", "gym_floor > 0.5", "max(wet, polish)"]:
		if not added in code:
			return "插入後缺少 %s" % added
	return ""


func test_surfaces_use_school_textures() -> String:
	var look: LevelLook = _look()
	for surface: String in L6Look.PATTERNS:
		var material: ShaderMaterial = look.material(surface)
		var pattern: String = L6Look.PATTERNS[surface]
		if material.get_shader_parameter("albedo_texture") != L6Look.texture(pattern):
			return "%s 沒有用 %s" % [surface, pattern]
		if material.get_shader_parameter("tile_meters") != L6Look.TILES[pattern]:
			return "%s 的貼圖尺寸不對" % surface
	return ""


func test_only_walls_have_dado_and_only_floor_has_gym_wood() -> String:
	var look: LevelLook = _look()
	for surface: String in ["wall", "floor", "ceiling", "pillar", "prop", "trim"]:
		var material: ShaderMaterial = look.material(surface)
		var walled: bool = surface in ["wall", "pillar"]
		if (material.get_shader_parameter("dado_height") > 0.0) != walled:
			return "%s 的牆裙設定不對" % surface
		if (material.get_shader_parameter("gym_floor") > 0.0) != (surface == "floor"):
			return "%s 的木地板設定不對" % surface
	return ""


func test_textures_are_deterministic() -> String:
	for pattern: String in L6Look.TILES:
		if L6Look.build_texture(pattern).get_image().get_data() != L6Look.build_texture(pattern).get_image().get_data():
			return "%s 兩次產生的像素不同" % pattern
	return ""


## 通道的錯色牆會在遊玩中建立新的 look：上下兩色都要跟著換，貼圖與 shader 要共用。
func test_wall_colour_change_keeps_textures_and_shader() -> String:
	var altered: Dictionary = LevelData.level("L6").duplicate(true)
	altered["theme"]["wall"] = "#336699"
	var first: ShaderMaterial = _look().material("wall")
	var second: ShaderMaterial = LevelLook.create(altered).material("wall")
	if first.shader != second.shader:
		return "shader 沒有共用"
	for key: String in ["albedo_texture", "grime_map"]:
		if first.get_shader_parameter(key) != second.get_shader_parameter(key):
			return "%s 沒有共用" % key
	for key: String in ["tint", "upper_color"]:
		if first.get_shader_parameter(key) == second.get_shader_parameter(key):
			return "%s 沒有改變" % key
	return ""


func test_lamp_hangs_under_ceiling_and_matches_surface_lighting() -> String:
	var look: LevelLook = _look()
	var mesh: Mesh = look.lamp_mesh()
	if mesh.get_surface_count() != 1:
		return "燈具應只有一個 surface"
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# 一個 chunk 最多 256 盞
	if points.size() / 3 > 24:
		return "燈具三角形太多：%d" % (points.size() / 3)
	var center: Vector3 = Vector3(0.0, -L6Look.TRAY_DEPTH * 0.5, 0.0)
	for i: int in range(0, points.size(), 3):
		# 順時針為正面，外積指向可見方向的反面，也就是燈具內部或上方
		var inward: Vector3 = (points[i + 1] - points[i]).cross(points[i + 2] - points[i])
		var outward: Vector3 = (points[i] + points[i + 1] + points[i + 2]) / 3.0 - center
		if inward.dot(outward) >= 0.0:
			return "三角形 %d 朝內" % (i / 3)
	if mesh.get_aabb().end.y > 0.0:
		return "燈具高出天花板"
	var lamp: ShaderMaterial = mesh.surface_get_material(0)
	for surface: String in ["wall", "floor", "ceiling", "pillar", "prop", "trim"]:
		var material: ShaderMaterial = look.material(surface)
		for pair: Array in [["lamp_off_rate", "lamp_off_rate"], ["lamp_flicker_rate", "flicker_rate"], ["lamp_spacing", "lamp_spacing"]]:
			if material.get_shader_parameter(pair[0]) != lamp.get_shader_parameter(pair[1]):
				return "%s 的 %s 與燈面不一致" % [surface, pair[0]]
	return ""


func test_evening_is_warmer_than_classes() -> String:
	var look: LevelLook = _look()
	var day: Color = look.environment({"light": 1.0}).ambient_light_color
	var evening: Color = look.environment({"light": 0.5}).ambient_light_color
	if day != Color.WHITE:
		return "上課區應是白光"
	if evening.r <= evening.b:
		return "傍晚區應偏暖"
	return ""
