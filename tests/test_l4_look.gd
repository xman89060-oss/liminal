extends RefCounted

const L4Look: GDScript = preload("res://src/visual/looks/l4.gd")
const L4Textures: GDScript = preload("res://src/visual/looks/l4_textures.gd")
const SURFACE_SHADER: Shader = preload("res://src/visual/surface.gdshader")


func _look() -> LevelLook:
	return LevelLook.create(LevelData.level("L4"))


## L4 的牆面分層是插進共用 shader 的；插入點被改掉時會悄悄失效。
func test_shared_shader_still_has_the_insert_points() -> String:
	for mark: String in [L4Look.MARK_FUNCTIONS, L4Look.MARK_ALBEDO, L4Look.MARK_LIT]:
		if SURFACE_SHADER.code.count(mark) != 1:
			return "surface.gdshader 的插入點應剛好一處：%s" % mark
	var code: String = L4Look.surface_shader().code
	for call: String in ["l4_surface.gdshaderinc", "l4_albedo(", "l4_sconces("]:
		if not call in code:
			return "組合後的 shader 缺少 %s" % call
	return ""


func test_wainscot_and_sconces_only_on_walls() -> String:
	var look: LevelLook = _look()
	for surface: String in ["wall", "pillar", "floor", "ceiling", "prop", "trim"]:
		var material: ShaderMaterial = look.material(surface)
		if material.shader != L4Look.surface_shader():
			return "%s 沒有用 L4 的 shader" % surface
		var layered: bool = material.get_shader_parameter("l4_trimwork") == 1.0
		if layered != (surface in ["wall", "pillar"]):
			return "%s 的牆面分層開關不對" % surface
	return ""


func test_textures_are_deterministic() -> String:
	for kind: String in L4Textures.TILES:
		var first: ImageTexture = L4Textures.build_texture(kind, Color("#6d2f33"), Color("#ffcf8a"))
		var second: ImageTexture = L4Textures.build_texture(kind, Color("#6d2f33"), Color("#ffcf8a"))
		if first.get_image().get_data() != second.get_image().get_data():
			return "%s 兩次產生的像素不同" % kind
	return ""


## 錯色牆通道在遊玩中建立新的 look，只能換色，不可重新產生貼圖。
func test_wall_colour_change_reuses_the_texture() -> String:
	var altered: Dictionary = LevelData.level("L4").duplicate(true)
	altered["theme"]["wall"] = "#336699"
	var first: ShaderMaterial = _look().material("wall")
	var second: ShaderMaterial = LevelLook.create(altered).material("wall")
	if first.get_shader_parameter("albedo_texture") != second.get_shader_parameter("albedo_texture"):
		return "壁紙貼圖沒有共用"
	if first.get_shader_parameter("tint") == second.get_shader_parameter("tint"):
		return "顏色沒有改變"
	return ""


## 每個 cell 一盞，三角形太多會吃掉 chunk 的預算。
func test_lamp_hangs_under_the_ceiling_and_stays_cheap() -> String:
	var mesh: Mesh = _look().lamp_mesh()
	if mesh.get_surface_count() != 1:
		return "燈具應只有一個 surface"
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if points.size() > 32 * 3:
		return "燈具三角形太多"
	for i: int in range(0, points.size(), 3):
		# Godot 以順時針為正面，外積方向與可見方向相反
		if (points[i + 1] - points[i]).cross(points[i + 2] - points[i]).y <= 0.0:
			return "三角形 %d 沒有朝下" % (i / 3)
	if mesh.get_aabb().end.y > 0.0:
		return "燈具高出天花板"
	return ""


func test_lamp_and_lit_surfaces_agree() -> String:
	var look: LevelLook = _look()
	var wall: ShaderMaterial = look.material("wall")
	var lamp: ShaderMaterial = look.lamp_mesh().surface_get_material(0)
	if wall.get_shader_parameter("lamp_off_rate") != lamp.get_shader_parameter("lamp_off_rate"):
		return "壞燈比例不一致"
	if wall.get_shader_parameter("lamp_flicker_rate") != lamp.get_shader_parameter("flicker_rate"):
		return "閃爍比例不一致"
	if wall.get_shader_parameter("lamp_spacing") != lamp.get_shader_parameter("lamp_spacing"):
		return "燈距不一致"
	return ""
