extends RefCounted

const SURFACES: Array[String] = ["wall", "floor", "ceiling", "pillar", "prop", "trim", "water"]


func _look(id: String) -> LevelLook:
	return LevelLook.create(LevelData.level(id))


func _pixels(look: LevelLook, surface: String) -> PackedByteArray:
	var texture: ImageTexture = (look.material(surface) as ShaderMaterial).get_shader_parameter("albedo_texture")
	return texture.get_image().get_data()


func test_every_level_has_every_surface_and_reuses_instances() -> String:
	for id: String in LevelData.ids():
		var look: LevelLook = _look(id)
		for surface: String in SURFACES:
			var first: Material = look.material(surface)
			if first == null:
				return "%s 缺少 %s" % [id, surface]
			if look.material(surface) != first:
				return "%s %s 不是同一實例" % [id, surface]
	return ""


func test_textures_are_deterministic() -> String:
	for surface: String in ["wall", "floor", "ceiling"]:
		if _pixels(_look("L0"), surface) != _pixels(_look("L0"), surface):
			return "%s 兩次產生的像素不同" % surface
	return ""


## L0 有專屬圖樣；theme.patterns 可覆寫。
func test_patterns_come_from_default_or_theme() -> String:
	var level: Dictionary = LevelData.level("L0")
	var meters: float = (LevelLook.create(level).material("wall") as ShaderMaterial).get_shader_parameter("tile_meters")
	if meters != 1.0:
		return "L0 牆沒有用壁紙"
	level["theme"]["patterns"] = {"wall": "carpet"}
	meters = (LevelLook.create(level).material("wall") as ShaderMaterial).get_shader_parameter("tile_meters")
	if meters != 1.6:
		return "theme.patterns 沒有生效"
	return ""


func test_environment_follows_zone_light() -> String:
	for id: String in LevelData.ids():
		var look: LevelLook = _look(id)
		var bright: Environment = look.environment({"light": 1.0})
		var dim: Environment = look.environment({"light": 0.5})
		if bright == look.environment({"light": 1.0}):
			return "%s environment 應回傳新實例" % id
		if not bright.fog_enabled or not is_equal_approx(dim.ambient_light_energy, bright.ambient_light_energy * 0.5):
			return "%s 區域亮度沒有反映在環境光" % id
		if dim.fog_light_color.get_luminance() >= bright.fog_light_color.get_luminance() or dim.fog_density <= bright.fog_density:
			return "%s 暗區的霧應較暗、較濃" % id
	return ""


## 單一 surface（一個 draw call），貼在原點下方且正面朝下。
func test_lamp_mesh_faces_down_under_origin() -> String:
	var mesh: Mesh = _look("L0").lamp_mesh()
	if mesh.get_surface_count() != 1:
		return "燈具應只有一個 surface"
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if points.size() > 30:
		return "燈具三角形太多"
	for i: int in range(0, points.size(), 3):
		# Godot 以順時針為正面，外積方向與可見方向相反
		if (points[i + 1] - points[i]).cross(points[i + 2] - points[i]).y <= 0.0:
			return "三角形 %d 沒有朝下" % (i / 3)
	if mesh.get_aabb().end.y > 0.0:
		return "燈具高出天花板"
	return ""
