extends RefCounted

const LookTextures: GDScript = preload("res://src/visual/look_textures.gd")

const SURFACES: Array[String] = ["wall", "floor", "ceiling", "pillar", "prop", "trim", "water"]


func _look(id: String) -> LevelLook:
	return LevelLook.create(LevelData.level(id))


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
	for pattern: String in LookTextures.TILE_METERS:
		if LookTextures.build(pattern, "x").get_image().get_data() != LookTextures.build(pattern, "x").get_image().get_data():
			return "%s 兩次產生的像素不同" % pattern
	return ""


## 通道的錯色牆會在遊玩中建立新的 look，換色不可重新產生貼圖。
func test_wall_colour_change_reuses_textures() -> String:
	var level: Dictionary = LevelData.level("L0")
	var altered: Dictionary = level.duplicate(true)
	altered["theme"]["wall"] = "#336699"
	var first: ShaderMaterial = LevelLook.create(level).material("wall")
	var second: ShaderMaterial = LevelLook.create(altered).material("wall")
	for key: String in ["albedo_texture", "grime_map"]:
		if first.get_shader_parameter(key) != second.get_shader_parameter(key):
			return "%s 沒有共用" % key
	if first.get_shader_parameter("tint") == second.get_shader_parameter("tint"):
		return "顏色沒有改變"
	return ""


## L0 由 looks/l0.gd 提供圖樣；沒有專屬檔案的世界用預設顆粒。
func test_level_specific_look_is_picked_up() -> String:
	if (_look("L0").material("wall") as ShaderMaterial).get_shader_parameter("tile_meters") != 1.2:
		return "L0 牆沒有用壁紙"
	var plain: Dictionary = LevelData.level("L0")
	plain["id"] = "no_such_look"
	if (LevelLook.create(plain).material("wall") as ShaderMaterial).get_shader_parameter("tile_meters") != 2.0:
		return "沒有專屬檔案的世界應使用預設圖樣"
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


## 燈光與污漬只在有專屬外觀的 L0 開啟；壞燈比例讀自 theme，燈面與受光面要一致。
func test_lamp_lighting_is_an_l0_feature() -> String:
	var look: LevelLook = _look("L0")
	var rate: float = LevelData.level("L0")["theme"]["dead_lamp_rate"]
	for surface: String in ["wall", "floor", "ceiling", "pillar"]:
		var material: ShaderMaterial = look.material(surface)
		if material.get_shader_parameter("lamp_strength") == null or material.get_shader_parameter("lamp_off_rate") != rate:
			return "L0 %s 沒有燈光參數" % surface
	var lamp: ShaderMaterial = look.lamp_mesh().surface_get_material(0)
	if lamp.get_shader_parameter("lamp_off_rate") != rate or lamp.get_shader_parameter("lamp_spacing") != 4.0:
		return "燈面與受光面的壞燈設定不一致"
	var plain: Dictionary = LevelData.level("L1")
	plain["id"] = "no_such_look"
	if (LevelLook.create(plain).material("wall") as ShaderMaterial).get_shader_parameter("lamp_strength") != null:
		return "沒有專屬檔案的世界不應開啟燈光"
	return ""


## 霧要在鏡頭裁切前蓋滿遠景，但不能近到看不清所在的房間。
func test_fog_hides_the_distance_before_the_camera_does() -> String:
	for id: String in LevelData.ids():
		var env: Environment = _look(id).environment({"light": 1.0})
		if env.fog_mode != Environment.FOG_MODE_DEPTH:
			return "%s 應使用距離霧" % id
		if env.fog_depth_end > GameWorld.view_distance(LevelData.level(id)):
			return "%s 霧蓋滿前就被鏡頭裁掉" % id
		if env.fog_depth_end < 20.0 or env.fog_depth_end > 50.0 or env.fog_depth_begin < 2.0:
			return "%s 能見距離不合理：%.1f～%.1f" % [id, env.fog_depth_begin, env.fog_depth_end]
	return ""


## 家具與管線依法線連續打光；牆、地、天花板用平面的打光。
func test_only_props_use_object_lighting() -> String:
	for id: String in LevelData.ids():
		var look: LevelLook = _look(id)
		for surface: String in ["wall", "floor", "ceiling", "pillar", "prop", "trim"]:
			var material: ShaderMaterial = look.material(surface)
			if material.get_shader_parameter("detail_map") != LookTextures.detail():
				return "%s %s 沒有細節法線圖" % [id, surface]
			var rounded: bool = material.get_shader_parameter("object_light") == 1.0
			if rounded != (surface in ["prop", "trim"]):
				return "%s %s 的 object_light 不對" % [id, surface]
	return ""
