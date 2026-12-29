extends Node3D
## 單獨查看 RoomBuilder 的結果：建出起點周圍的 chunk，用正式的玩家走動。

const PLAYER: PackedScene = preload("res://src/player/player.tscn")

@export var level_id: String = "L0"
@export var world_seed: int = 1
## 以起點為中心，周圍建幾圈 chunk
@export var radius: int = 1

var player: Player


func _ready() -> void:
	var level: Dictionary = LevelData.level(level_id)
	var generator: MapGenerator = LevelData.generator(world_seed, level_id)
	var look: LevelLook = LevelLook.create(level)
	var cell: float = level["cell_size"]
	for z: int in range(-radius, radius + 1):
		for x: int in range(-radius, radius + 1):
			var chunk: Node3D = RoomBuilder.build(generator.generate(Vector2i(x, z)), level, look)
			chunk.position = Vector3(x, 0, z) * MapGenerator.SIZE * cell
			add_child(chunk)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = look.environment(generator.zone_at(Vector2i.ZERO))
	add_child(environment)
	player = PLAYER.instantiate()
	player.position = Vector3(8.5 * cell, 0, 8.5 * cell)
	add_child(player)
