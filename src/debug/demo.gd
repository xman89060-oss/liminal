extends Node3D
## 單獨試用除錯面板：用串流模組走動，按傳送會真的移動或換世界。

const PLAYER: PackedScene = preload("res://src/player/player.tscn")

@export var world_seed: int = 1

var player: Player
var panel: DebugPanel
var streamer: ChunkStreamer

var _level_id: String = ""
var _level: Dictionary
var _generator: MapGenerator
var _look: LevelLook
var _environment: WorldEnvironment = WorldEnvironment.new()
var _environment_chunk: Vector2i


func _ready() -> void:
	ClueBuilder.setup(world_seed)
	add_child(_environment)
	streamer = ChunkStreamer.new()
	add_child(streamer)
	player = PLAYER.instantiate()
	add_child(player)
	panel = DebugPanel.new()
	panel.teleport_requested.connect(_teleport)
	add_child(panel)
	var start: Dictionary = DebugTeleport.to_chunk(world_seed, MapGenerator.START_LEVEL, Vector2i.ZERO)
	_teleport(player.peer_id, start["level_id"], start["position"], start["yaw"])
	panel.set_open(true)


func _process(_delta: float) -> void:
	streamer.set_viewers({player.peer_id: player.position})
	# 腳下的 chunk 還沒建好就先停住，否則會掉出地圖
	player.set_physics_process(streamer.is_ready_at(player.position))
	var chunk: Vector2i = DebugTeleport.chunk_of(player.position, _level)
	if chunk != _environment_chunk:
		_update_environment(chunk)


func _teleport(peer_id: int, level_id: String, to: Vector3, yaw: float) -> void:
	if peer_id != player.peer_id:
		return
	player.position = to
	player.rotation.y = yaw
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	if level_id != _level_id:
		_level_id = level_id
		_level = LevelData.level(level_id)
		_generator = LevelData.generator(world_seed, level_id)
		_look = LevelLook.create(_level)
		streamer.setup(world_seed, level_id)
		panel.setup(world_seed, level_id)
	_update_environment(DebugTeleport.chunk_of(to, _level))


func _update_environment(chunk: Vector2i) -> void:
	_environment_chunk = chunk
	_environment.environment = _look.environment(_generator.zone_at(chunk))
