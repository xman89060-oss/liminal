class_name AmbientAudio
extends Node
## 環境聲與腳步聲。參數讀自 level["theme"]，全部可省略：
## hum_db 嗡鳴音量、hum_hz 嗡鳴基頻、air_db 底噪音量、step_db 腳步音量、
## step_hardness 地面硬度 0（地毯）～1（磁磚）。

const DEFAULTS: Dictionary = {"hum_db": -20.0, "hum_hz": 120.0, "air_db": -26.0, "step_db": -8.0, "step_hardness": 0.3}
const STEP_VARIANTS: int = 3
const VOICES: int = 3

var _hum: AudioStreamPlayer
var _air: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer] = []
var _steps: Dictionary = {}
var _cache: Dictionary = {}
var _jobs: Array[Callable] = []
var _next_voice: int = 0
var _last_variant: int = -1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_hum = _add_player()
	_air = _add_player()
	for i: int in VOICES:
		_voices.append(_add_player())


func play_level(level: Dictionary) -> void:
	var theme: Dictionary = level.get("theme", {})
	var hum_hz: float = _param(theme, "hum_hz")
	var hardness: float = _param(theme, "step_hardness")
	_hum.volume_db = _param(theme, "hum_db")
	_air.volume_db = _param(theme, "air_db")
	for voice: AudioStreamPlayer in _voices:
		voice.volume_db = _param(theme, "step_db")
	_steps = {"floor": [], "water": []}
	# 網頁沒有執行緒，一個影格只合成一個聲音，切換世界時才不會卡住。
	_jobs = [
		_start_loop.bind(_hum, "hum %s" % hum_hz, SoundSynth.hum.bind(hum_hz)),
		_start_loop.bind(_air, "air", SoundSynth.air),
	]
	for i: int in STEP_VARIANTS:
		_jobs.append(_add_step.bind("floor", "step %s %d" % [hardness, i], SoundSynth.step.bind(hardness, i)))
		_jobs.append(_add_step.bind("water", "splash %d" % i, SoundSynth.splash.bind(i)))
	set_process(true)


## surface 為 "water" 時是水聲，其他一律當作實心地面。
func footstep(surface: String) -> void:
	var variants: Array = _steps.get("water" if surface == "water" else "floor", [])
	if variants.is_empty():
		return
	var index: int = _rng.randi_range(0, variants.size() - 1)
	# 連續兩步用同一個聲音聽起來像機器。
	if index == _last_variant:
		index = (index + 1) % variants.size()
	_last_variant = index
	var voice: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	voice.stream = variants[index]
	voice.pitch_scale = _rng.randf_range(0.92, 1.08)
	if voice.is_inside_tree():
		voice.play()


func _process(_delta: float) -> void:
	if _jobs.is_empty():
		set_process(false)
		return
	var job: Callable = _jobs.pop_front()
	job.call()


func _param(theme: Dictionary, key: String) -> float:
	return float(theme.get(key, DEFAULTS[key]))


func _add_player() -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	add_child(player)
	return player


func _cached(key: String, make: Callable) -> AudioStreamWAV:
	if not _cache.has(key):
		_cache[key] = make.call()
	return _cache[key]


func _start_loop(player: AudioStreamPlayer, key: String, make: Callable) -> void:
	var stream: AudioStreamWAV = _cached(key, make)
	if player.stream == stream and player.playing:
		return
	player.stream = stream
	if player.is_inside_tree():
		player.play()


func _add_step(kind: String, key: String, make: Callable) -> void:
	_steps[kind].append(_cached(key, make))
