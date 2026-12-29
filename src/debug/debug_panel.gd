class_name DebugPanel
extends CanvasLayer
## 除錯面板：種子、世界、座標、FPS 與傳送。左上角按鈕、F3 或 ` 開關。
## 正式遊玩看不到：網頁版要在網址後面加 ?debug 才建立（見 allowed()）。
## 不更動滑鼠鎖定（放開滑鼠會讓暫停選單跳出），鎖定中用快捷鍵操作。
## 面板只提出傳送要求，實際移動玩家與切換世界由接收方處理，之後要再呼叫 setup()。

signal teleport_requested(peer_id: int, level_id: String, position: Vector3, yaw: float)

const REFRESH_SECONDS: float = 0.25
const FONT_SIZE: int = 24
const BUTTON_SIZE: Vector2 = Vector2(150, 72)
const TOGGLE_KEYS: Array[Key] = [KEY_F3, KEY_QUOTELEFT]
## [快捷鍵, 按鈕文字, 動作]
const ACTIONS: Array = [
	[KEY_1, "1 Origin", "origin"], [KEY_2, "2 Passage", "passage"], [KEY_3, "3 Clue", "clue"], [KEY_4, "4 Exit", "exit"],
	[KEY_J, "J  X-", "west"], [KEY_L, "L  X+", "east"], [KEY_I, "I  Z-", "north"], [KEY_K, "K  Z+", "south"],
	[KEY_BRACKETLEFT, "[ World-", "previous_world"], [KEY_BRACKETRIGHT, "] World+", "next_world"],
]
const STEPS: Dictionary = {"west": Vector2i.LEFT, "east": Vector2i.RIGHT, "north": Vector2i.UP, "south": Vector2i.DOWN}

var peer_id: int = 1
var world_seed: int = 0
var level_id: String = MapGenerator.START_LEVEL
var is_open: bool = false
var toggle_button: Button
var info_label: Label
var message_label: Label
## 動作名稱 -> Button
var buttons: Dictionary = {}

var _panel: PanelContainer
var _elapsed: float = 0.0


func _init() -> void:
	# 在暫停畫面（10）之下
	layer = 5
	var root: Control = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme: Theme = UiKit.theme()
	theme.default_font_size = FONT_SIZE
	root.theme = theme
	add_child(root)

	var column: VBoxContainer = VBoxContainer.new()
	column.position = Vector2(16, 16)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	root.add_child(column)

	toggle_button = _button("DBG", func() -> void: set_open(not is_open), Vector2(80, 80))
	toggle_button.modulate.a = 0.6
	column.add_child(toggle_button)

	_panel = PanelContainer.new()
	_panel.visible = false
	var background: StyleBoxFlat = StyleBoxFlat.new()
	background.bg_color = Color(UiKit.BACKGROUND, 0.75)
	background.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", background)
	column.add_child(_panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)

	info_label = Label.new()
	box.add_child(info_label)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for action: Array in ACTIONS:
		buttons[action[2]] = _button(action[1], run_action.bind(action[2]), BUTTON_SIZE)
		grid.add_child(buttons[action[2]])
	message_label = Label.new()
	box.add_child(message_label)


## 這次執行要不要建立面板。網頁版看網址；桌面的除錯版（編輯器、檢查）一律建立。
static func allowed() -> bool:
	if OS.has_feature("web"):
		return asked_by_url(str(JavaScriptBridge.eval("window.location.search", true)))
	return OS.is_debug_build()


## search 是網址中 ? 起的部分，例如 "?debug" 或 "?x=1&debug=1"。
static func asked_by_url(search: String) -> bool:
	for part: String in search.trim_prefix("?").split("&", false):
		if part.get_slice("=", 0) == "debug":
			return true
	return false


func setup(new_seed: int, new_level_id: String) -> void:
	world_seed = new_seed
	level_id = new_level_id
	if is_open:
		refresh()


func set_open(on: bool) -> void:
	is_open = on
	_panel.visible = on
	if on:
		refresh()


func refresh() -> void:
	var lines: Array[String] = ["Seed %d   World %s" % [world_seed, level_id]]
	var player: Node3D = _player()
	if player == null:
		lines.append("Pos -\nChunk -")
	else:
		var level: Dictionary = LevelData.level(level_id)
		var at: Vector3 = player.global_position
		var chunk: Vector2i = DebugTeleport.chunk_of(at, level)
		var cell: Vector2i = DebugTeleport.cell_of(at, level)
		lines.append("Pos %.1f, %.1f, %.1f" % [at.x, at.y, at.z])
		lines.append("Chunk %d, %d   Cell %d, %d" % [chunk.x, chunk.y, cell.x, cell.y])
	lines.append("FPS %d" % Engine.get_frames_per_second())
	info_label.text = "\n".join(lines)


func run_action(action: String) -> void:
	var here: Vector2i = _current_chunk()
	var target: Dictionary = {}
	if action == "origin":
		target = DebugTeleport.to_chunk(world_seed, level_id, Vector2i.ZERO)
	elif action == "passage":
		target = DebugTeleport.to_passage(world_seed, level_id, here)
	elif action == "clue":
		target = DebugTeleport.to_clue(world_seed, level_id, here)
	elif action == "exit":
		target = DebugTeleport.to_exit(world_seed)
	elif STEPS.has(action):
		target = DebugTeleport.to_chunk(world_seed, level_id, here + STEPS[action])
	elif action == "previous_world" or action == "next_world":
		var ids: Array[String] = LevelData.ids()
		var offset: int = 1 if action == "next_world" else -1
		target = DebugTeleport.to_chunk(world_seed, ids[posmod(ids.find(level_id) + offset, ids.size())], Vector2i.ZERO)
	if target.is_empty():
		message_label.text = "No %s in %s" % [action, level_id]
		return
	message_label.text = "-> %s chunk %d, %d" % [target["level_id"], target["chunk"].x, target["chunk"].y]
	teleport_requested.emit(peer_id, target["level_id"], target["position"], target["yaw"])


static func find_player(players: Array, id: int) -> Node3D:
	for node: Node in players:
		if node is Node3D and node.get("peer_id") == id:
			return node
	return null


func _process(delta: float) -> void:
	if not is_open:
		return
	_elapsed += delta
	if _elapsed >= REFRESH_SECONDS:
		_elapsed = 0.0
		refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode in TOGGLE_KEYS:
		set_open(not is_open)
	elif not is_open or not _run_hotkey(key.physical_keycode):
		return
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _run_hotkey(code: Key) -> bool:
	for action: Array in ACTIONS:
		if action[0] == code:
			run_action(action[2])
			return true
	return false


func _player() -> Node3D:
	return find_player(get_tree().get_nodes_in_group("players"), peer_id) if is_inside_tree() else null


func _current_chunk() -> Vector2i:
	var player: Node3D = _player()
	return Vector2i.ZERO if player == null else DebugTeleport.chunk_of(player.global_position, LevelData.level(level_id))


func _button(text: String, action: Callable, size: Vector2) -> Button:
	var result: Button = UiKit.button(text, action, size)
	# 方向鍵是移動鍵，按鈕不可搶焦點
	result.focus_mode = Control.FOCUS_NONE
	result.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return result
