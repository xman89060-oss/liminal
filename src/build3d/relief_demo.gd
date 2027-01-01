extends Node3D
## 單獨試玩高低差：西北下沉區、東北階梯高台、西南歪斜地板、東南下沉水池。

const PLAYER: PackedScene = preload("res://src/player/player.tscn")
const ROOM_CELLS: int = 8
const FEATURES: Array[Dictionary] = [
	{"type": "pit", "rect": [2, 2, 4, 3], "depth": 1.0, "ramps": ["S"]},
	{"type": "platform", "rect": [3, 3, 3, 2], "height": 0.9, "ramps": ["S", "W"], "steps": true},
	{"type": "platform", "rect": [3.5, 2, 1, 4], "height": 0.45, "ramps": ["W", "E"], "run": 6.0},
	{"type": "pit", "rect": [2, 2, 4, 3], "depth": 1.4, "ramps": ["W", "E"], "steps": true, "fill": "water"},
]

@export var level_id: String = "L0"

var player: Player


func _ready() -> void:
	var level: Dictionary = LevelData.level(level_id)
	var look: LevelLook = LevelLook.create(level)
	var plan: ChunkPlan = _plan()
	add_child(RoomBuilder.build(plan, level, look))
	var water: Node3D = WaterBuilder.build(plan, level, look)
	if water != null:
		add_child(water)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = look.environment(level["zones"][0])
	add_child(environment)
	var cell: float = level["cell_size"]
	player = PLAYER.instantiate()
	player.position = Vector3(4.0 * cell, 0, 7.0 * cell)
	add_child(player)


## 四間 8×8 cell 的房間，相鄰處中間四格打通。
func _plan() -> ChunkPlan:
	var plan: ChunkPlan = ChunkPlan.new()
	plan.cells.resize(MapGenerator.SIZE * MapGenerator.SIZE)
	for i: int in FEATURES.size():
		var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
		room.rect = Rect2i(i % 2 * ROOM_CELLS, i / 2 * ROOM_CELLS, ROOM_CELLS, ROOM_CELLS)
		room.template = {"footprint": [ROOM_CELLS, ROOM_CELLS], "relief": [FEATURES[i]]}
		plan.rooms.append(room)
		for z: int in ROOM_CELLS:
			for x: int in ROOM_CELLS:
				plan.cells[(room.rect.position.y + z) * MapGenerator.SIZE + room.rect.position.x + x] = i
	for along: int in [2, 3, 4, 5, 10, 11, 12, 13]:
		plan.openings[Vector3i(ROOM_CELLS - 1, along, MapGenerator.E)] = "wide"
		plan.openings[Vector3i(ROOM_CELLS, along, MapGenerator.W)] = "wide"
		plan.openings[Vector3i(along, ROOM_CELLS - 1, MapGenerator.S)] = "wide"
		plan.openings[Vector3i(along, ROOM_CELLS, MapGenerator.N)] = "wide"
	return plan
