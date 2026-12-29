extends RefCounted

const L2_SHADER: Shader = preload("res://src/visual/looks/l2.gdshader")
const L2_LOOK: GDScript = preload("res://src/visual/looks/l2.gd")

const SURFACES: Array[String] = ["wall", "floor", "ceiling", "pillar", "prop", "trim"]


func _look() -> LevelLook:
	return LevelLook.create(LevelData.level("L2"))


func test_surfaces_use_l2_shader_with_distinct_kinds() -> String:
	var look: LevelLook = _look()
	var kinds: Dictionary = {}
	for surface: String in SURFACES:
		var material: ShaderMaterial = look.material(surface) as ShaderMaterial
		if material == null or material.shader != L2_SHADER:
			return "%s 沒有用 L2 的 shader" % surface
		kinds[material.get_shader_parameter("kind")] = true
	return "" if kinds.size() == 5 else "地、牆、天花板、管線、鐵器應各有自己的處理"


## 燈面與受光面要用同一組壞燈與閃爍設定，否則熄掉的燈下面還是亮的。
func test_lamp_and_surfaces_agree() -> String:
	var look: LevelLook = _look()
	var lamp: ShaderMaterial = look.lamp_mesh().surface_get_material(0)
	var wall: ShaderMaterial = look.material("wall")
	for pair: Array in [["lamp_off_rate", "lamp_off_rate"], ["lamp_spacing", "lamp_spacing"], ["flicker_rate", "lamp_flicker_rate"]]:
		if lamp.get_shader_parameter(pair[0]) != wall.get_shader_parameter(pair[1]):
			return "%s 不一致" % pair[0]
	return ""


## shader 假設燈在 (x + z) 為偶數的格子；RoomBuilder 改了擺法這裡要跟著改。
func test_lamps_sit_on_the_checkerboard_the_shader_assumes() -> String:
	var level: Dictionary = LevelData.level("L2")
	var plan: ChunkPlan = LevelData.generator(7, "L2").generate(Vector2i(-1, 2))
	var cell: float = level["cell_size"]
	var positions: PackedVector3Array = RoomBuilder.lamps(plan, level)
	if positions.size() != MapGenerator.SIZE * MapGenerator.SIZE / 2:
		return "燈的數量不是半數格子"
	for at: Vector3 in positions:
		if (floori(at.x / cell) + floori(at.z / cell)) % 2 != 0:
			return "燈不在棋盤格上：%s" % at
	return ""


## 一個 chunk 有 128 盞燈，三角形要省。
func test_lamp_hangs_under_ceiling_within_budget() -> String:
	var mesh: Mesh = _look().lamp_mesh()
	if mesh.get_surface_count() != 1:
		return "燈具應只有一個 surface"
	var triangles: int = (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	if triangles > 40:
		return "燈具三角形太多：%d" % triangles
	if mesh.get_aabb().end.y > 0.001 or mesh.get_aabb().position.y < -0.2:
		return "燈具高度超出範圍"
	return ""


func test_textures_are_deterministic() -> String:
	for pattern: String in L2_LOOK.TILES:
		if L2_LOOK.build_texture(pattern).get_image().get_data() != L2_LOOK.build_texture(pattern).get_image().get_data():
			return "%s 兩次產生的像素不同" % pattern
	return ""


## 通道的錯色牆在遊玩中建立，只能換顏色，不可重新產生貼圖。
func test_wall_colour_change_reuses_textures() -> String:
	var altered: Dictionary = LevelData.level("L2").duplicate(true)
	altered["theme"]["wall"] = "#336699"
	var first: ShaderMaterial = _look().material("wall")
	var second: ShaderMaterial = LevelLook.create(altered).material("wall")
	for key: String in ["albedo_texture", "grime_map"]:
		if first.get_shader_parameter(key) != second.get_shader_parameter(key):
			return "%s 沒有共用" % key
	return "" if first.get_shader_parameter("tint") != second.get_shader_parameter("tint") else "顏色沒有改變"
