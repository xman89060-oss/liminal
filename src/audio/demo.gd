extends Control
## 單獨試聽用：切換世界的環境聲、觸發腳步聲、模擬行走。

## 還沒有世界用到的聲音，單獨試聽用的組合。
const PREVIEWS: Dictionary = {
	"Wind": {"wind_db": -12},
	"Insect": {"events": [{"sound": "insect", "db": -14, "gap": [1, 3]}]},
	"Elevator": {"reverb": 0.7, "events": [{"sound": "elevator", "db": -12, "gap": [2, 4]}]},
}

var _audio: AmbientAudio = AmbientAudio.new()
var _walk: Timer = Timer.new()
var _surface: String = "floor"


func _ready() -> void:
	add_child(_audio)
	add_child(_walk)
	_walk.wait_time = 0.55
	_walk.timeout.connect(func() -> void: _audio.footstep(_surface))

	var box: VBoxContainer = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(box)
	var levels: HFlowContainer = HFlowContainer.new()
	box.add_child(levels)
	for id: String in LevelData.ids():
		_add_button(levels, id, func() -> void: _audio.play_level(LevelData.level(id)))
	for label: String in PREVIEWS:
		_add_button(levels, label, func() -> void: _audio.play_level({"theme": PREVIEWS[label]}))
	for surface: String in ["floor", "water", "balls"]:
		_add_button(box, "Step: " + surface, func() -> void:
			_surface = surface
			_audio.footstep(surface))
	_add_button(box, "Walk / stop", func() -> void:
		if _walk.is_stopped():
			_walk.start()
		else:
			_walk.stop())
	_audio.play_level(LevelData.level("L0"))


func _add_button(parent: Control, label: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(140, 80)
	button.pressed.connect(action)
	parent.add_child(button)
