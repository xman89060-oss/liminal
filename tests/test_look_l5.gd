extends RefCounted

const L5Look: GDScript = preload("res://src/visual/looks/l5.gd")


func _look() -> LevelLook:
	return LevelLook.create(LevelData.level("L5"))


func test_surfaces_use_office_textures() -> String:
	var look: LevelLook = _look()
	var wanted: Dictionary = {"wall": "office_panels", "floor": "carpet_tiles", "ceiling": "office_ceiling"}
	for surface: String in wanted:
		var material: ShaderMaterial = look.material(surface)
		if material.get_shader_parameter("albedo_texture") != L5Look.texture(wanted[surface]):
			return "%s 沒有用 %s" % [surface, wanted[surface]]
		if material.get_shader_parameter("tile_meters") != L5Look.TILES[wanted[surface]]:
			return "%s 的貼圖尺寸不對" % surface
	return ""


func test_textures_are_deterministic() -> String:
	for pattern: String in L5Look.TILES:
		if L5Look.build_texture(pattern).get_image().get_data() != L5Look.build_texture(pattern).get_image().get_data():
			return "%s 兩次產生的像素不同" % pattern
	return ""


## 通道的錯色牆會在遊玩中建立新的 look，換色不可重新產生貼圖。
func test_wall_colour_change_reuses_textures() -> String:
	var altered: Dictionary = LevelData.level("L5").duplicate(true)
	altered["theme"]["wall"] = "#336699"
	var first: ShaderMaterial = _look().material("wall")
	var second: ShaderMaterial = LevelLook.create(altered).material("wall")
	for key: String in ["albedo_texture", "grime_map"]:
		if first.get_shader_parameter(key) != second.get_shader_parameter(key):
			return "%s 沒有共用" % key
	if first.get_shader_parameter("tint") == second.get_shader_parameter("tint"):
		return "顏色沒有改變"
	return ""


## 燈盤置中於 cell，邊緣要落在天花板格線上。
func test_troffer_sits_on_the_ceiling_grid() -> String:
	var cell: float = LevelData.level("L5")["cell_size"]
	var tile: float = L5Look.TILES["office_ceiling"] / 2.0
	var edge: float = (cell - L5Look.TROFFER) / 2.0
	if not is_zero_approx(fposmod(edge, tile)):
		return "燈盤邊緣 %.3f 沒有對齊 %.3f 的格線" % [edge, tile]
	return ""


func test_lamp_faces_down_and_matches_surface_lighting() -> String:
	var look: LevelLook = _look()
	var mesh: Mesh = look.lamp_mesh()
	if mesh.get_surface_count() != 1:
		return "燈具應只有一個 surface"
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# 一個 chunk 最多 256 盞
	if points.size() / 3 > 24:
		return "燈具三角形太多：%d" % (points.size() / 3)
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


func test_after_hours_is_bluer_than_workfloor() -> String:
	var look: LevelLook = _look()
	var day: Color = look.environment({"light": 1.0}).ambient_light_color
	var night: Color = look.environment({"light": 0.55}).ambient_light_color
	if day != Color.WHITE:
		return "一般辦公區應是白光"
	if night.b <= night.r:
		return "加班區應偏藍"
	return ""
