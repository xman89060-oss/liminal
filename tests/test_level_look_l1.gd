extends RefCounted

const L1Look: GDScript = preload("res://src/visual/looks/l1.gd")


func _look() -> LevelLook:
	return LevelLook.create(LevelData.level("L1"))


## 塗裝靠在共用 shader 插程式；共用 shader 改版後插入點消失要能發現。
func test_paint_is_inserted_into_the_surface_shader() -> String:
	if not LevelLook.SURFACE_SHADER.code.contains(L1Look.PAINT_ANCHOR):
		return "surface.gdshader 的塗裝插入點不見了"
	var code: String = L1Look.paint_shader().code
	if not code.contains("uniform int paint_mode") or not code.contains("paint_mode == 2"):
		return "塗裝程式沒有插入"
	return ""


func test_each_surface_gets_its_own_paint() -> String:
	var look: LevelLook = _look()
	for surface: String in ["floor", "pillar", "ceiling"]:
		var material: ShaderMaterial = look.material(surface)
		var expected: int = {"floor": L1Look.PAINT_FLOOR, "pillar": L1Look.PAINT_PILLAR, "ceiling": L1Look.PAINT_CEILING}[surface]
		if material.shader != L1Look.paint_shader() or material.get_shader_parameter("paint_mode") != expected:
			return "%s 塗裝不對" % surface
	if (look.material("wall") as ShaderMaterial).shader != LevelLook.SURFACE_SHADER:
		return "牆不應有塗裝"
	return ""


## 受光面、燈面、水中倒影要對同一盞燈有一致的好壞判定。
func test_lamp_settings_match_between_surfaces_lamp_and_water() -> String:
	var look: LevelLook = _look()
	var wall: ShaderMaterial = look.material("wall")
	var water: ShaderMaterial = look.material("water")
	var lamp: ShaderMaterial = look.lamp_mesh().surface_get_material(0)
	for key: String in ["lamp_off_rate", "lamp_spacing"]:
		if wall.get_shader_parameter(key) != lamp.get_shader_parameter(key) or wall.get_shader_parameter(key) != water.get_shader_parameter(key):
			return "%s 不一致" % key
	return ""


func test_lamp_is_one_small_surface_under_the_ceiling() -> String:
	var mesh: Mesh = _look().lamp_mesh()
	if mesh.get_surface_count() != 1:
		return "燈具應只有一個 surface"
	var arrays: Array = mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if points.size() > 60:
		return "燈具三角形太多"
	for i: int in range(0, points.size(), 3):
		# Godot 以順時針為正面，外積方向與可見方向相反
		if (points[i + 1] - points[i]).cross(points[i + 2] - points[i]).dot(normals[i]) >= 0.0:
			return "三角形 %d 朝內" % (i / 3)
	if mesh.get_aabb().end.y > 0.0:
		return "燈具高出天花板"
	return ""


func test_concrete_textures_are_shared_between_instances() -> String:
	var first: ShaderMaterial = _look().material("wall")
	var second: ShaderMaterial = _look().material("wall")
	if first.get_shader_parameter("albedo_texture") != second.get_shader_parameter("albedo_texture"):
		return "清水模貼圖重複產生"
	return ""
