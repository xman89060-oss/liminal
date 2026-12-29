class_name GameWorld
extends Node3D
## 一局遊戲：把串流地圖、外觀、玩家、聲音、選單與存檔組合起來，並負責切換世界。
## 切換流程：黑幕落下 → 換地圖並生成周圍的 chunk → 黑幕掀開。

signal quit_requested
## 走進了真正的出口，此時畫面已全黑。
signal escaped(world_seed: int)

const PLAYER: PackedScene = preload("res://src/player/player.tscn")
const PAUSE: PackedScene = preload("res://src/ui/pause_menu.tscn")
const AUTOSAVE_SECONDS: float = 5.0
const LOCAL_PEER: int = 1
## passage_to 的特殊值，不是世界 id
const ESCAPE: String = "ESCAPE"
const FADE_OUT_SECONDS: float = 0.3
const FADE_IN_SECONDS: float = 0.8
## 黑幕下每個影格花在生成地圖的時間上限。卡一點看不出來，但聲音不能斷。
const LOAD_BUDGET_MSEC: int = 24
## 霧幾乎蓋掉一切的距離 = VIEW_FOG / 霧密度，更遠的不必畫。
const VIEW_FOG: float = 3.5
const VIEW_MIN: float = 60.0
const VIEW_MAX: float = 150.0
## 載入時先建好的材質，一個影格一個
const SURFACES: Array[String] = ["wall", "floor", "ceiling", "pillar", "trim", "prop", "water"]

var world_seed: int = 0
var level_id: String = MapGenerator.START_LEVEL
var state: WorldState = WorldState.new()
## peer_id -> Player
var players: Dictionary = {}
var streamer: ChunkStreamer
var audio: AmbientAudio
var pause_menu: PauseMenu
var debug_panel: DebugPanel

var _level: Dictionary = {}
var _generator: MapGenerator
var _look: LevelLook
var _environment: ZoneEnvironment = ZoneEnvironment.new()
var _curtain: Curtain = Curtain.new()
var _zone_chunk: Vector2i
## 黑幕落下後要去的地方；空字典表示沒有要離開
var _destination: Dictionary = {}
var _loading: bool = false
var _escaped: bool = false
var _prewarm: Array[Callable] = []
var _saved: Dictionary = {}


## save 為空字典時開新局。須在加入場景樹之後呼叫。
func start(new_seed: int, save: Dictionary = {}) -> void:
	world_seed = new_seed
	state.from_dict(save.get("state", {}))
	ClueBuilder.setup(world_seed)

	add_child(_environment)
	streamer = ChunkStreamer.new()
	# 與載入時預建材質的是同一個實例
	streamer.look_factory = func(_unused: Dictionary) -> LevelLook: return _look
	streamer.chunk_ready.connect(_on_chunk_ready)
	add_child(streamer)
	audio = AmbientAudio.new()
	add_child(audio)
	var player: Player = _add_player(LOCAL_PEER)
	player.look_sensitivity = UserSettings.shared().look_sensitivity
	player.stepped.connect(audio.footstep)
	add_child(_curtain)
	_add_debug_panel()
	_add_pause_menu(player)

	var timer: Timer = Timer.new()
	timer.wait_time = AUTOSAVE_SECONDS
	timer.autostart = true
	timer.timeout.connect(save_game)
	add_child(timer)

	var stored: Dictionary = save.get("players", {}).get(LOCAL_PEER, {})
	_enter(save.get("level_id", MapGenerator.START_LEVEL), Vector2i.ZERO, stored)


## 正在離開、載入或已逃脫，這段時間不接受新的傳送。
func is_busy() -> bool:
	return _loading or _escaped or not _destination.is_empty()


## 黑幕落下後前往別處。pose 有可站立的位置時照用，否則在 chunk 內挑落點。
func travel(target_level: String, chunk: Vector2i, pose: Dictionary = {}) -> void:
	if is_busy():
		return
	_destination = {"level_id": target_level, "chunk": chunk, "pose": pose}
	for player: Player in players.values():
		player.velocity = Vector3.ZERO
		player.set_physics_process(false)
	_curtain.fade_to(1.0, FADE_OUT_SECONDS)


func _process(delta: float) -> void:
	advance(delta)


## 推進一個影格。
func advance(delta: float) -> void:
	_curtain.advance(delta)
	_environment.advance(delta)
	if _escaped:
		return
	if not _destination.is_empty():
		if _curtain.alpha() >= 1.0:
			_arrive()
		return
	if _loading:
		_load()
		return
	_watch()
	_update_zone()
	for player: Player in players.values():
		# 腳下的 chunk 還沒建好就先停住，否則會掉出地圖
		player.set_physics_process(streamer.is_ready_at(player.position))


## 位置仍可站人就沿用，否則回這個 chunk 的落點。回傳 {"position": Vector3, "yaw": float}。
static func start_pose(space: ChunkSpace, stored: Dictionary) -> Dictionary:
	var feet: Variant = stored.get("position")
	# 貼著牆時距離剛好等於半徑，檢查要略寬鬆
	if feet is Vector3 and space.is_clear(feet, ChunkSpace.PLAYER_RADIUS - 0.02):
		return {"position": feet, "yaw": float(stored.get("yaw", 0.0))}
	var spawn: Vector3 = space.spawn_position()
	return {"position": spawn, "yaw": space.open_yaw(spawn)}


static func view_distance(level: Dictionary) -> float:
	var density: float = float(level.get("theme", {}).get("fog_density", 0.015))
	return clampf(VIEW_FOG / maxf(density, 0.001), VIEW_MIN, VIEW_MAX)


func save_data() -> Dictionary:
	var poses: Dictionary = {}
	for peer_id: int in players:
		var player: Player = players[peer_id]
		poses[peer_id] = {"position": player.position, "yaw": player.rotation.y}
	return {"world_seed": world_seed, "level_id": level_id, "state": state.to_dict(), "players": poses}


## 沒有變化就不寫，網頁版每次寫檔都會同步到 IndexedDB。
func save_game() -> void:
	# 離開途中玩家還站在通道裡，存下來的話讀檔會卡在觸發區；逃脫後存檔要保持清空
	if _escaped or not _destination.is_empty():
		return
	var data: Dictionary = save_data()
	if data != _saved and SaveGame.write(data):
		_saved = data


func _notification(what: int) -> void:
	# 手機切到別的 App 後分頁可能直接被回收
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not players.is_empty():
			save_game()


func _arrive() -> void:
	var target: Dictionary = _destination
	_destination = {}
	if target["level_id"] == ESCAPE:
		_escaped = true
		escaped.emit(world_seed)
		return
	_enter(target["level_id"], target["chunk"], target["pose"])


## 在黑幕下把玩家放進目的地，之後由 _load() 生成周圍。
func _enter(target_level: String, chunk: Vector2i, pose: Dictionary) -> void:
	_loading = true
	_curtain.fade_to(1.0, 0.0)
	if _generator == null or target_level != level_id:
		level_id = target_level
		_level = LevelData.level(level_id)
		_generator = LevelData.generator(world_seed, level_id)
		_look = LevelLook.create(_level)
		streamer.setup(world_seed, level_id)
		audio.play_level(_level)
		_prewarm = _prewarm_jobs()

	var feet: Variant = pose.get("position")
	if feet is Vector3:
		chunk = ChunkSpace.chunk_at(feet, _level)
	var arrival: Dictionary = start_pose(ChunkSpace.new(_generator.generate(chunk), _level), pose)
	var player: Player = players[LOCAL_PEER]
	player.position = arrival["position"]
	player.rotation.y = arrival["yaw"]
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	(player.get_node("Head/Camera") as Camera3D).far = view_distance(_level)

	_zone_chunk = ChunkSpace.chunk_at(player.position, _level)
	_environment.snap(_look.environment(_generator.zone_at(_zone_chunk)))
	debug_panel.setup(world_seed, level_id)
	save_game()


func _load() -> void:
	if not _prewarm.is_empty():
		(_prewarm.pop_front() as Callable).call()
		return
	_watch()
	var begin: int = Time.get_ticks_msec()
	while not _surroundings_ready():
		streamer.step()
		if Time.get_ticks_msec() - begin >= LOAD_BUDGET_MSEC:
			return
	_loading = false
	for player: Player in players.values():
		player.set_physics_process(true)
	_curtain.fade_to(0.0, FADE_IN_SECONDS)


func _prewarm_jobs() -> Array[Callable]:
	var jobs: Array[Callable] = []
	for surface: String in SURFACES:
		jobs.append(_look.material.bind(surface))
	jobs.append(_look.lamp_mesh)
	jobs.append(PassageBuilder.wrong_wall_material.bind(_level))
	return jobs


func _watch() -> void:
	var positions: Dictionary = {}
	for peer_id: int in players:
		positions[peer_id] = (players[peer_id] as Player).position
	streamer.set_viewers(positions)


## 本機玩家周圍 3×3 個 chunk 都建好了；更遠的在霧裡慢慢補。
func _surroundings_ready() -> bool:
	var size: float = MapGenerator.SIZE * float(_level["cell_size"])
	var at: Vector3 = (players[LOCAL_PEER] as Player).position
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if not streamer.is_ready_at(at + Vector3(dx, 0, dz) * size):
				return false
	return true


func _update_zone() -> void:
	var chunk: Vector2i = ChunkSpace.chunk_at((players[LOCAL_PEER] as Player).position, _level)
	if chunk != _zone_chunk:
		_zone_chunk = chunk
		_environment.blend_to(_look.environment(_generator.zone_at(chunk)))


## 串流模組不回報節點，所以每有新 chunk 就找還沒接上的通道。
func _on_chunk_ready(_coord: Vector2i) -> void:
	for node: Node in streamer.find_children("*", "Area3D", true, false):
		var trigger: PassageTrigger = node as PassageTrigger
		if trigger != null and not trigger.entered.is_connected(_on_passage):
			trigger.entered.connect(_on_passage)


## 其他連線者走進通道不影響本機看到的世界。
func _on_passage(peer_id: int, plan: ChunkPlan) -> void:
	if peer_id != LOCAL_PEER or is_busy() or plan.passage_to.is_empty():
		return
	if plan.passage_to == ESCAPE:
		travel(ESCAPE, plan.coord)
	else:
		travel(plan.passage_to, _generator.arrival_chunk(plan.coord, plan.passage_to))


func _add_player(peer_id: int) -> Player:
	var player: Player = PLAYER.instantiate()
	player.peer_id = peer_id
	add_child(player)
	players[peer_id] = player
	return player


func _add_debug_panel() -> void:
	debug_panel = DebugPanel.new()
	debug_panel.peer_id = LOCAL_PEER
	debug_panel.teleport_requested.connect(func(peer_id: int, target_level: String, to: Vector3, yaw: float) -> void:
		if peer_id == LOCAL_PEER:
			travel(target_level, Vector2i.ZERO, {"position": to, "yaw": yaw}))
	add_child(debug_panel)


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
