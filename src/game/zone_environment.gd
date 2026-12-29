class_name ZoneEnvironment
extends WorldEnvironment
## 目前位置的環境光與霧。區域以 chunk 為單位，依玩家位置在相鄰四個 chunk 中心之間內插：
## 走向不同亮度的區域時跟著腳步漸變，沒有界線，站著不動時畫面也不會自己改變。

const BLENDED: Array[StringName] = [&"background_color", &"ambient_light_color", &"ambient_light_energy", &"fog_light_color", &"fog_density"]

var _look: LevelLook
var _generator: MapGenerator
var _chunk_size: float = 0.0
## Vector2i -> Environment，該 chunk 所屬區域的環境
var _zones: Dictionary = {}


## 換世界時呼叫，直接套用該位置的環境。
func enter(look: LevelLook, generator: MapGenerator, chunk_size: float, position: Vector3) -> void:
	_look = look
	_generator = generator
	_chunk_size = chunk_size
	_zones.clear()
	# 不漸變的屬性整個世界相同，拿哪一區當底都一樣
	environment = _zone(Vector2i.ZERO).duplicate()
	follow(position)


## 依位置混合環境。chunk 中心完全是自己區域的樣子。
func follow(position: Vector3) -> void:
	var u: float = position.x / _chunk_size - 0.5
	var v: float = position.z / _chunk_size - 0.5
	var corner: Vector2i = Vector2i(floori(u), floori(v))
	var east: float = u - corner.x
	var south: float = v - corner.y
	var near: Array[Environment] = [_zone(corner), _zone(corner + Vector2i(1, 0)), _zone(corner + Vector2i(0, 1)), _zone(corner + Vector2i(1, 1))]
	var weights: Array[float] = [(1.0 - east) * (1.0 - south), east * (1.0 - south), (1.0 - east) * south, east * south]
	for key: StringName in BLENDED:
		var mixed: Variant = near[0].get(key) * weights[0]
		for i: int in range(1, 4):
			mixed += near[i].get(key) * weights[i]
		environment.set(key, mixed)


func _zone(coord: Vector2i) -> Environment:
	if not _zones.has(coord):
		_zones[coord] = _look.environment(_generator.zone_at(coord))
	return _zones[coord]
