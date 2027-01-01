class_name WaterArea
extends Area3D
## 一個房間（或一個下沉區）的水域、球池。依玩家目前所在的全部水域決定 water_depth 與 wade_surface，
## 因為跨房間、跨 chunk 時「進入新水域」與「離開舊水域」的先後沒有保證。

const LAYER: int = 4
const PLAYER_MASK: int = 2
const META: StringName = &"water_areas"

## 最深處的深度（公尺）
var depth: float = 0.0
## 腳步聲名稱："water" 或 "balls"
var wade_surface: String = "water"
## true 時深度 = 液面 − 腳底，隨玩家上下坡道、階梯改變；液面在本節點上方 depth / 2
var follow_feet: bool = false

var _players: Array[Player] = []


func _init() -> void:
	collision_layer = LAYER
	collision_mask = PLAYER_MASK
	body_entered.connect(enter)
	body_exited.connect(exit)


func _physics_process(_delta: float) -> void:
	if follow_feet:
		for player: Player in _players:
			_apply(player, _entries(player))


func enter(body: Node3D) -> void:
	if body is Player:
		if not body in _players:
			_players.append(body)
		_apply(body, _entries(body))


## chunk 卸載時引擎也會發出 body_exited，不需另外清理。
func exit(body: Node3D) -> void:
	if body is Player:
		_players.erase(body)
		var entries: Dictionary = _entries(body)
		entries.erase(get_instance_id())
		_write(body, entries)


func _entries(player: Player) -> Dictionary:
	return player.get_meta(META, {})


func _apply(player: Player, entries: Dictionary) -> void:
	var here: float = depth
	if follow_feet and is_inside_tree() and player.is_inside_tree():
		here = clampf(global_position.y + depth / 2.0 - player.global_position.y, 0.0, depth)
	entries[get_instance_id()] = [here, wade_surface]
	_write(player, entries)


func _write(player: Player, entries: Dictionary) -> void:
	player.set_meta(META, entries)
	var deepest: float = 0.0
	var surface: String = "water"
	for entry: Array in entries.values():
		if entry[0] > deepest:
			deepest = entry[0]
			surface = entry[1]
	player.water_depth = deepest
	player.wade_surface = surface
