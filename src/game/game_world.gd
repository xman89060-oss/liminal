class_name GameWorld
extends Node3D
## 一局遊戲：把地圖、外觀、玩家、聲音、暫停選單與存檔組合起來。
## 目前只建起點的單一 chunk。

signal quit_requested

const PLAYER: PackedScene = preload("res://src/player/player.tscn")
const PAUSE: PackedScene = preload("res://src/ui/pause_menu.tscn")
const AUTOSAVE_SECONDS: float = 5.0
const LOCAL_PEER: int = 1

var world_seed: int = 0
var level_id: String = MapGenerator.START_LEVEL
var state: WorldState = WorldState.new()
## peer_id -> Player
var players: Dictionary = {}
var audio: AmbientAudio
var pause_menu: PauseMenu

var _saved: Dictionary = {}


## save 為空字典時開新局。須在加入場景樹之後呼叫。
func start(new_seed: int, save: Dictionary = {}) -> void:
	world_seed = new_seed
	level_id = save.get("level_id", MapGenerator.START_LEVEL)
	state.from_dict(save.get("state", {}))

	var level: Dictionary = LevelData.level(level_id)
	var generator: MapGenerator = LevelData.generator(world_seed, level_id)
	var plan: ChunkPlan = generator.generate(Vector2i.ZERO)
	var look: LevelLook = LevelLook.create(level)
	var space: ChunkSpace = ChunkSpace.new(plan, level)

	add_child(RoomBuilder.build(plan, level, look))
	_add_seal(space, look)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = look.environment(plan.zone)
	add_child(environment)

	audio = AmbientAudio.new()
	add_child(audio)
	audio.play_level(level)

	var player: Player = _add_player(LOCAL_PEER, start_pose(space, save, LOCAL_PEER))
	player.look_sensitivity = UserSettings.shared().look_sensitivity
	player.stepped.connect(audio.footstep)
	_add_pause_menu(player)

	var timer: Timer = Timer.new()
	timer.wait_time = AUTOSAVE_SECONDS
	timer.autostart = true
	timer.timeout.connect(save_game)
	add_child(timer)
	save_game()


## 存檔位置仍可站人就沿用，否則回出生點。回傳 {"position": Vector3, "yaw": float}。
static func start_pose(space: ChunkSpace, save: Dictionary, peer_id: int) -> Dictionary:
	var stored: Dictionary = save.get("players", {}).get(peer_id, {})
	var feet: Variant = stored.get("position")
	# 貼著牆時距離剛好等於半徑，檢查要略寬鬆
	if feet is Vector3 and space.is_clear(feet, ChunkSpace.PLAYER_RADIUS - 0.02):
		return {"position": feet, "yaw": float(stored.get("yaw", 0.0))}
	var spawn: Vector3 = space.spawn_position()
	return {"position": spawn, "yaw": space.open_yaw(spawn)}


func save_data() -> Dictionary:
	var poses: Dictionary = {}
	for peer_id: int in players:
		var player: Player = players[peer_id]
		poses[peer_id] = {"position": player.position, "yaw": player.rotation.y}
	return {"world_seed": world_seed, "level_id": level_id, "state": state.to_dict(), "players": poses}


## 沒有變化就不寫，網頁版每次寫檔都會同步到 IndexedDB。
func save_game() -> void:
	var data: Dictionary = save_data()
	if data != _saved and SaveGame.write(data):
		_saved = data


func _notification(what: int) -> void:
	# 手機切到別的 App 後分頁可能直接被回收
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not players.is_empty():
			save_game()


func _add_player(peer_id: int, pose: Dictionary) -> Player:
	var player: Player = PLAYER.instantiate()
	player.peer_id = peer_id
	player.position = pose["position"]
	player.rotation.y = pose["yaw"]
	add_child(player)
	players[peer_id] = player
	return player


## 要在玩家之後加入，Esc 才會先由暫停選單處理。
func _add_pause_menu(player: Player) -> void:
	pause_menu = PAUSE.instantiate()
	pause_menu.set_world_seed(world_seed)
	pause_menu.opened.connect(func() -> void:
		player.set_input_enabled(false)
		save_game())
	pause_menu.closed.connect(player.set_input_enabled.bind(true))
	pause_menu.quit_requested.connect(func() -> void:
		save_game()
		quit_requested.emit())
	pause_menu.settings_panel.changed.connect(func(settings: UserSettings) -> void:
		player.look_sensitivity = settings.look_sensitivity)
	add_child(pause_menu)


func _add_seal(space: ChunkSpace, look: LevelLook) -> void:
	var mesher: ChunkMesher = ChunkMesher.new()
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "SealBody"
	body.collision_layer = RoomBuilder.WORLD_LAYER
	body.collision_mask = 0
	for bounds: AABB in space.seal_boxes():
		mesher.box("wall", bounds)
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = bounds.size
		shape.shape = box
		shape.position = bounds.get_center()
		body.add_child(shape)
	add_child(body)
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.name = "Seal"
	visual.mesh = mesher.mesh(look)
	add_child(visual)
