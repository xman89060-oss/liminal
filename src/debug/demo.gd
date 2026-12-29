extends Node3D
## 單獨試用除錯面板：建出玩家周圍 3×3 個 chunk，按傳送會真的移動或換世界。
## 串流模組的替身，換 chunk 時會頓一下。

const PLAYER: PackedScene = preload("res://src/player/player.tscn")
const RADIUS: int = 1

@export var world_seed: int = 1

var player: Player
var panel: DebugPanel

var _level_id: String = ""
var _level: Dictionary
var _generator: MapGenerator
var _look: LevelLook
var _environment: WorldEnvironment = WorldEnvironment.new()
## chunk 座標 -> Node3D
var _chunks: Dictionary = {}
var _center: Vector2i


func _ready() -> void:
	add_child(_environment)
	player = PLAYER.instantiate()
	panel = DebugPanel.new()
	panel.teleport_requested.connect(_teleport)
	add_child(panel)
	var start: Dictionary = DebugTeleport.to_chunk(world_seed, MapGenerator.START_LEVEL, Vector2i.ZERO)
	_load_level(start["level_id"])
	player.position = start["position"]
	_build_around(start["chunk"])
	add_child(player)
	panel.set_open(true)


func _physics_process(_delta: float) -> void:
	_build_around(DebugTeleport.chunk_of(player.position, _level))


func _teleport(peer_id: int, level_id: String, position_to: Vector3, yaw: float) -> void:
	if peer_id != player.peer_id:
		return
	if level_id != _level_id:
		_load_level(level_id)
	_build_around(DebugTeleport.chunk_of(position_to, _level))
	player.position = position_to
	player.rotation.y = yaw
	player.velocity = Vector3.ZERO


func _load_level(level_id: String) -> void:
	for chunk: Node3D in _chunks.values():
		chunk.queue_free()
		remove_child(chunk)
	_chunks.clear()
	_level_id = level_id
	_level = LevelData.level(level_id)
	_generator = LevelData.generator(world_seed, level_id)
	_look = LevelLook.create(_level)
	panel.setup(world_seed, level_id)


func _build_around(center: Vector2i) -> void:
	if center == _center and _chunks.has(center):
		return
	_center = center
	_environment.environment = _look.environment(_generator.zone_at(center))
	var size: float = MapGenerator.SIZE * float(_level["cell_size"])
	for coord: Vector2i in _chunks.keys():
		if maxi(absi(coord.x - center.x), absi(coord.y - center.y)) > RADIUS:
			_chunks[coord].queue_free()
			_chunks.erase(coord)
	for z: int in range(-RADIUS, RADIUS + 1):
		for x: int in range(-RADIUS, RADIUS + 1):
			var coord: Vector2i = center + Vector2i(x, z)
			if _chunks.has(coord):
				continue
			var chunk: Node3D = RoomBuilder.build(_generator.generate(coord), _level, _look)
			chunk.position = Vector3(coord.x, 0, coord.y) * size
			add_child(chunk)
			_chunks[coord] = chunk
