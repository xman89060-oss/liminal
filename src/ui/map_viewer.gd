extends Node2D
## 地圖檢視器：拖曳平移，按鈕縮放、換樓層、換種子。M1 完成後改由選單開啟。

const PX: int = 10
const KEEP_MARGIN: int = 2

var _levels: Array[String] = LevelData.ids()
var _level_index: int = 0
var _world_seed: int = 1
var _level: Dictionary
var _generator: MapGenerator
var _chunks: Dictionary = {}
var _info: Label

@onready var _camera: Camera2D = $Camera2D


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#2b2a27"))
	var bar: HFlowContainer = $UI/Bar
	_add_button(bar, "Level", func() -> void: _level_index = (_level_index + 1) % _levels.size(); _reload())
	_add_button(bar, "Seed", func() -> void: _world_seed = randi_range(1, 99999); _reload())
	_add_button(bar, "+", func() -> void: _zoom(1.4))
	_add_button(bar, "-", func() -> void: _zoom(1.0 / 1.4))
	_info = Label.new()
	bar.add_child(_info)
	_reload()


func _process(_delta: float) -> void:
	var size: float = MapGenerator.SIZE * PX
	var half: Vector2 = get_viewport_rect().size / _camera.zoom / 2
	var from: Vector2i = Vector2i(((_camera.position - half) / size).floor())
	var to: Vector2i = Vector2i(((_camera.position + half) / size).floor())
	for coord: Vector2i in _chunks.keys():
		if coord.x < from.x - KEEP_MARGIN or coord.y < from.y - KEEP_MARGIN or coord.x > to.x + KEEP_MARGIN or coord.y > to.y + KEEP_MARGIN:
			_chunks[coord].queue_free()
			_chunks.erase(coord)
	# 每影格最多產生一個，避免卡頓
	for z: int in range(from.y, to.y + 1):
		for x: int in range(from.x, to.x + 1):
			if not _chunks.has(Vector2i(x, z)):
				_add_chunk(Vector2i(x, z))
				return


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_camera.position -= event.relative / _camera.zoom
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.0 / 1.15)


func _add_chunk(coord: Vector2i) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.centered = false
	sprite.texture = ImageTexture.create_from_image(MapImage.draw(_generator.generate(coord), _level, PX))
	sprite.position = Vector2(coord * MapGenerator.SIZE * PX)
	add_child(sprite)
	_chunks[coord] = sprite


func _zoom(factor: float) -> void:
	_camera.zoom = (_camera.zoom * factor).clamp(Vector2(0.5, 0.5), Vector2(6, 6))


func _reload() -> void:
	for sprite: Sprite2D in _chunks.values():
		sprite.queue_free()
	_chunks.clear()
	_level = LevelData.level(_levels[_level_index])
	_generator = LevelData.generator(_world_seed, _levels[_level_index])
	_info.text = "%s  seed %d" % [_levels[_level_index], _world_seed]


func _add_button(bar: Container, text: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(72, 56)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	bar.add_child(button)
