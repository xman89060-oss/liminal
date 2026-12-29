extends RefCounted

const L3Look: GDScript = preload("res://src/visual/looks/l3.gd")


func _level() -> Dictionary:
	return LevelData.level("L3")


func _look() -> LevelLook:
	return LevelLook.create(_level())


func test_tile_image_is_deterministic() -> String:
	if L3Look.tile_image().get_data() != L3Look.tile_image().get_data():
		return "兩次產生的磁磚像素不同"
	return ""


func test_room_surfaces_are_tiled_with_their_own_size() -> String:
	var look: LevelLook = _look()
	var sizes: Array = []
	for surface: String in ["wall", "floor", "ceiling"]:
		var material: ShaderMaterial = look.material(surface)
		if material.get_shader_parameter("albedo_texture") != (look.material("wall") as ShaderMaterial).get_shader_parameter("albedo_texture"):
			return "%s 沒有共用磁磚貼圖" % surface
		sizes.append(material.get_shader_parameter("tile_meters"))
	if sizes != [1.2, 1.6, 2.4]:
		return "磁磚尺寸錯誤：%s" % str(sizes)
	if (look.material("prop") as ShaderMaterial).get_shader_parameter("albedo_texture") == (look.material("wall") as ShaderMaterial).get_shader_parameter("albedo_texture"):
		return "家具不應鋪磁磚"
	return ""


## 水面的倒影要對得上燈具的格子與天花板高度。
func test_water_reflects_the_lamp_grid() -> String:
	var level: Dictionary = _level()
	var water: ShaderMaterial = _look().material("water") as ShaderMaterial
	if water == null:
		return "L3 的水應為自訂 shader"
	if water.get_shader_parameter("lamp_spacing") != float(level["cell_size"]) or water.get_shader_parameter("ceiling_height") != float(level["height"]):
		return "倒影與燈具位置不一致"
	return ""


func test_skylight_is_one_surface_under_the_ceiling() -> String:
	var mesh: Mesh = _look().lamp_mesh()
	if mesh.get_surface_count() != 1:
		return "燈具應只有一個 surface"
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if points.size() > 30:
		return "燈具三角形太多"
	for i: int in range(0, points.size(), 3):
		if (points[i + 1] - points[i]).cross(points[i + 2] - points[i]).y <= 0.0:
			return "三角形 %d 沒有朝下" % (i / 3)
	if mesh.get_aabb().end.y > 0.0 or mesh.get_aabb().size.x >= float(_level()["cell_size"]):
		return "燈具超出天花板或格子"
	return ""


## 通道的錯色牆在遊玩中建立，不可重新產生貼圖。
func test_wrong_wall_reuses_textures() -> String:
	var altered: Dictionary = _level().duplicate(true)
	altered["theme"]["wall"] = "#cc8888"
	var first: ShaderMaterial = _look().material("wall")
	var second: ShaderMaterial = LevelLook.create(altered).material("wall")
	for key: String in ["albedo_texture", "grime_map"]:
		if first.get_shader_parameter(key) != second.get_shader_parameter(key):
			return "%s 沒有共用" % key
	if first.get_shader_parameter("tint") == second.get_shader_parameter("tint"):
		return "顏色沒有改變"
	return ""
