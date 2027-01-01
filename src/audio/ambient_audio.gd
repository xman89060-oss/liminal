class_name AmbientAudio
extends Node
## 環境聲與腳步聲。參數讀自 level["theme"]，全部可省略：
## hum_db 嗡鳴音量、hum_hz 嗡鳴基頻、air_db 底噪音量、step_db 腳步音量、
## step_hardness 地面硬度 0（地毯）～1（磁磚）、reverb 腳步與遠處聲音的殘響 0～1、
## water_db 水聲循環的音量（沒寫就沒有水聲）、wind_db 風聲循環的音量（沒寫就沒有風）、
## events 偶爾傳來的聲音 [{"sound": EventSynth.NAMES 之一, "db": 音量, "gap": [最短, 最長安靜秒數]}]。

const DEFAULTS: Dictionary = {"hum_db": -20.0, "hum_hz": 120.0, "air_db": -26.0, "step_db": -8.0, "step_hardness": 0.3, "reverb": 0.0}
const STEP_VARIANTS: int = 3
## 有殘響時腳步聲的餘音較長，聲道太少會被下一步切掉。
const VOICES: int = 5
const MAX_EVENTS: int = 3
## 進入世界後第一次傳來的時間（秒）
const FIRST_DELAY: Vector2 = Vector2(1.5, 5.0)

var _hum: AudioStreamPlayer
var _air: AudioStreamPlayer
var _water: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _event_players: Array[AudioStreamPlayer] = []
## 每個元素：{"player", "streams", "db", "gap": Vector2, "wait": 距離下次的秒數}
var _events: Array[Dictionary] = []
var _voices: Array[AudioStreamPlayer] = []
var _steps: Dictionary = {}
var _cache: Dictionary = {}
var _jobs: Array[Callable] = []
var _next_voice: int = 0
var _last_variant: int = -1
var _reverb: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_hum = _add_player()
	_air = _add_player()
	_water = _add_player()
	_wind = _add_player()
	for i: int in MAX_EVENTS:
		_event_players.append(_add_player())
	for i: int in VOICES:
		_voices.append(_add_player())


func play_level(level: Dictionary) -> void:
	var theme: Dictionary = level.get("theme", {})
	var hum_hz: float = _param(theme, "hum_hz")
	var hardness: float = _param(theme, "step_hardness")
	var reverb: float = _param(theme, "reverb")
	_reverb = reverb
	# 上一個世界的鐘聲、水聲、風聲不該跟著過來。
	for player: AudioStreamPlayer in [_water, _wind] + _event_players:
		player.stop()
		player.stream = null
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
		_jobs.append(_add_step.bind("floor", "step %s %s %d" % [hardness, reverb, i], SoundSynth.step.bind(hardness, i, reverb)))
		_jobs.append(_add_step.bind("water", "splash %s %d" % [reverb, i], SoundSynth.splash.bind(i, reverb)))
	if theme.has("water_db"):
		_water.volume_db = float(theme["water_db"])
		_jobs.append(_start_loop.bind(_water, "water", EventSynth.water))
	if theme.has("wind_db"):
		_wind.volume_db = float(theme["wind_db"])
		_jobs.append(_start_loop.bind(_wind, "wind", EventSynth.wind))
	_events = []
	var specs: Array = theme.get("events", [])
	for i: int in mini(specs.size(), MAX_EVENTS):
		_add_event(_event_players[i], specs[i], reverb)
	set_process(true)


## surface 為 "water" 是水聲、"balls" 是球池，其他一律當作實心地面。
func footstep(surface: String) -> void:
	# 球池很少見，第一次踩進去才合成，其他世界切換時不必多等；合成完之前的那一步沒有聲音。
	if surface == "balls" and not _steps.is_empty() and not _steps.has("balls"):
		_queue_ball_steps()
	var variants: Array = _steps.get(surface if surface in ["water", "balls"] else "floor", [])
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


func _process(delta: float) -> void:
	if not _jobs.is_empty():
		var job: Callable = _jobs.pop_front()
		job.call()
		return
	if _events.is_empty():
		set_process(false)
		return
	for event: Dictionary in _events:
		event["wait"] -= delta
		if event["wait"] <= 0.0:
			_play_event(event)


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


func _queue_ball_steps() -> void:
	_steps["balls"] = []
	for i: int in STEP_VARIANTS:
		_jobs.append(_add_step.bind("balls", "balls %s %d" % [_reverb, i], SoundSynth.balls.bind(i, _reverb)))
	set_process(true)


func _add_event(player: AudioStreamPlayer, spec: Dictionary, reverb: float) -> void:
	var sound: String = spec["sound"]
	var gap: Array = spec["gap"]
	var streams: Array[AudioStreamWAV] = []
	_events.append({"player": player, "streams": streams, "db": float(spec["db"]), "gap": Vector2(gap[0], gap[1]), "wait": _rng.randf_range(FIRST_DELAY.x, FIRST_DELAY.y)})
	for i: int in EventSynth.VARIANTS:
		var key: String = "%s %s %d" % [sound, reverb, i]
		_jobs.append(func() -> void: streams.append(_cached(key, EventSynth.make.bind(sound, i, reverb))))


func _play_event(event: Dictionary) -> void:
	var streams: Array[AudioStreamWAV] = event["streams"]
	var player: AudioStreamPlayer = event["player"]
	var gap: Vector2 = event["gap"]
	player.stream = streams[_rng.randi_range(0, streams.size() - 1)]
	# 忽大忽小、音高略有不同，聽起來像從不同的遠處傳來。
	player.volume_db = float(event["db"]) - _rng.randf_range(0.0, 6.0)
	player.pitch_scale = _rng.randf_range(0.97, 1.03)
	if player.is_inside_tree():
		player.play()
	# 安靜的時間從這次放完才開始算。
	event["wait"] = player.stream.get_length() + _rng.randf_range(gap.x, gap.y)
