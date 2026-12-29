extends LevelLook
## L0 黃廳：褪色壁紙、潮濕地毯、泛黃礦纖天花板；日光燈的光斑、壞燈造成的暗處、底片感。


## 蓋掉 RELIEF 的部分值
const SURFACE_FEEL: Dictionary = {
	"wall": {"relief_strength": 1.2, "detail_strength": 0.3, "specular_amount": 0.04},
	"floor": {"relief_strength": 2.6, "detail_strength": 0.55, "specular_amount": 0.0},
	"ceiling": {"relief_strength": 1.8},
}


func environment(zone: Dictionary) -> Environment:
	var result: Environment = super(zone)
	var light: float = zone.get("light", 1.0)
	# 遠處沒入昏黃的陰影，而不是亮色的霧
	var haze: Color = _color("wall", Color.GRAY).darkened(0.5 + 0.3 * maxf(0.0, 1.0 - light))
	result.background_color = haze
	result.fog_light_color = haze
	result.ambient_light_color = Color.WHITE
	result.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	result.tonemap_white = 4.0
	result.tonemap_exposure = 1.3
	return result


func _pattern(surface: String) -> String:
	return {"wall": "wallpaper", "floor": "carpet", "ceiling": "ceiling_tiles"}.get(surface, "grain")


func _build_material(surface: String) -> Material:
	var result: Material = super(surface)
	if result is ShaderMaterial:
		var params: Dictionary = {
			"lamp_strength": 1.15,
			"lamp_spacing": _cell,
			"lamp_height": _height,
			"lamp_off_rate": float(_theme.get("dead_lamp_rate", 0.0)),
			"lamp_flicker_rate": float(_theme.get("flicker_rate", 0.0)),
			"lamp_color": _color("light", Color.WHITE),
			"fill_light": 0.42,
			"shadow_tint": Color(0.87, 0.85, 0.73),
			"grime_map": LookTextures.grime("L0/grime"),
			"grime_strength": 0.3 if surface in ["prop", "trim"] else 0.85,
			"sheen": 0.22,
			"film": 0.8,
		}
		for key: String in params:
			(result as ShaderMaterial).set_shader_parameter(key, params[key])
	return result


func _build_lamp() -> ArrayMesh:
	var mesh: ArrayMesh = super()
	var lamp: ShaderMaterial = mesh.surface_get_material(0)
	lamp.set_shader_parameter("lamp_off_rate", float(_theme.get("dead_lamp_rate", 0.0)))
	lamp.set_shader_parameter("intensity", 1.7)
	return mesh


func _relief(surface: String) -> Dictionary:
	return super(surface).merged(SURFACE_FEEL.get(surface, {}), true)
