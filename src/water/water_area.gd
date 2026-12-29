class_name WaterArea
extends Area3D
## 一個房間的水域。依玩家目前所在的全部水域決定 water_depth，
## 因為跨房間、跨 chunk 時「進入新水域」與「離開舊水域」的先後沒有保證。

const LAYER: int = 4
const PLAYER_MASK: int = 2
const META: StringName = &"water_areas"

var depth: float = 0.0


func _init() -> void:
	collision_layer = LAYER
	collision_mask = PLAYER_MASK
	body_entered.connect(enter)
	body_exited.connect(exit)


func enter(body: Node3D) -> void:
	if body is Player:
		var areas: Dictionary = body.get_meta(META, {})
		areas[get_instance_id()] = depth
		_apply(body, areas)


## chunk 卸載時引擎也會發出 body_exited，不需另外清理。
func exit(body: Node3D) -> void:
	if body is Player:
		var areas: Dictionary = body.get_meta(META, {})
		areas.erase(get_instance_id())
		_apply(body, areas)


func _apply(player: Player, areas: Dictionary) -> void:
	player.set_meta(META, areas)
	var deepest: float = 0.0
	for value: float in areas.values():
		deepest = maxf(deepest, value)
	player.water_depth = deepest
