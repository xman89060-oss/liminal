class_name Player
extends CharacterBody3D
## 第一人稱玩家。原點在腳底。

signal stepped(surface: String)

const MOUSE_SENSITIVITY: float = 0.0025
const TOUCH_SENSITIVITY: float = 0.005

var peer_id: int = 1
var water_depth: float = 0.0
## 目前所在水域的腳步聲名稱，由水域設定；球池是 "balls"
var wade_surface: String = "water"
## 滑鼠與觸控轉視角的共同倍率，由設定畫面決定。
var look_sensitivity: float = 1.0

var _input_enabled: bool = true
var _touch: TouchInput = TouchInput.new()
var _walked: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera
@onready var _overlay: Control = $TouchLayer/Overlay


func _ready() -> void:
	_overlay.touch = _touch
	get_viewport().size_changed.connect(_update_fov)
	_update_fov()
	# 關閉輸入的玩家（未來的其他連線者）不可搶走本機鏡頭
	if _input_enabled:
		_camera.make_current()


## 關閉時放開滑鼠並停止移動，給選單與黑屏使用。
func set_input_enabled(on: bool) -> void:
	var was_enabled: bool = _input_enabled
	_input_enabled = on
	if not on:
		_touch.reset()
		if was_enabled and is_inside_tree():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_node_ready():
		_overlay.queue_redraw()
		if on:
			_camera.make_current()


func _notification(what: int) -> void:
	# 切到別的 App 時可能收不到放開事件，搖桿會卡住
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_touch.reset()
		if is_node_ready():
			_overlay.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not _input_enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch.press(event.index, event.position, get_viewport().get_visible_rect().size.x)
		else:
			_touch.release(event.index)
		_overlay.queue_redraw()
	elif event is InputEventScreenDrag:
		_look(_touch.drag(event.index, event.position, event.relative) * TOUCH_SENSITIVITY)
		_overlay.queue_redraw()
	elif event.device == InputEvent.DEVICE_ID_EMULATION:
		# 觸控模擬出的滑鼠事件已由上面處理，再吃一次會重複轉動
		return
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# 瀏覽器只允許在使用者點擊時鎖定游標
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(event.screen_relative * MOUSE_SENSITIVITY)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	var input: Vector2 = Vector2.ZERO
	var running: bool = false
	if _input_enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back") + _touch.move_vector()
		running = Input.is_action_pressed("run") or _touch.is_running()
	var target: Vector3 = PlayerMotion.velocity(input, rotation.y, running, water_depth)
	velocity.x = target.x
	velocity.z = target.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - _gravity * delta
	var before: Vector3 = position
	move_and_slide()
	_count_steps(Vector2(position.x - before.x, position.z - before.z).length())


## 用實際位移計步，頂著牆走不會有腳步聲。
func _count_steps(distance: float) -> void:
	if not is_on_floor():
		return
	_walked += distance
	if _walked >= PlayerMotion.STRIDE:
		_walked = fmod(_walked, PlayerMotion.STRIDE)
		stepped.emit(PlayerMotion.surface(water_depth, wade_surface))


func _look(delta: Vector2) -> void:
	var turn: Vector2 = delta * look_sensitivity
	rotate_y(-turn.x)
	_head.rotation.x = PlayerMotion.pitch(_head.rotation.x, -turn.y)


func _update_fov() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	_camera.fov = PlayerMotion.vertical_fov(size.x / maxf(size.y, 1.0))
