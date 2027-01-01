extends RefCounted


func _samples(stream: AudioStreamWAV) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(stream.data.size() / 2)
	for i: int in result.size():
		result[i] = stream.data.decode_s16(i * 2) / 32767.0
	return result


func _drain(audio: AmbientAudio) -> void:
	while not audio._jobs.is_empty():
		audio._process(0.0)


func test_loops_are_seamless() -> String:
	for stream: AudioStreamWAV in [SoundSynth.hum(120.0), SoundSynth.hum(87.3), SoundSynth.air()]:
		var samples: PackedFloat32Array = _samples(stream)
		if stream.loop_mode != AudioStreamWAV.LOOP_FORWARD or stream.loop_end != samples.size():
			return "循環設定錯誤"
		var largest: float = 0.0
		for i: int in range(1, samples.size()):
			largest = maxf(largest, absf(samples[i] - samples[i - 1]))
		var seam: float = absf(samples[0] - samples[samples.size() - 1])
		if seam > largest:
			return "接點跳動 %f 大於內部最大值 %f" % [seam, largest]
	return ""


func test_footsteps_end_silently_and_differ() -> String:
	for stream: AudioStreamWAV in [SoundSynth.step(0.0, 0), SoundSynth.step(1.0, 0), SoundSynth.splash(0)]:
		var samples: PackedFloat32Array = _samples(stream)
		if stream.loop_mode != AudioStreamWAV.LOOP_DISABLED or samples[samples.size() - 1] != 0.0:
			return "腳步聲不該循環，尾端要歸零"
	if SoundSynth.step(0.3, 0).data == SoundSynth.step(0.3, 1).data:
		return "兩個變化版本相同"
	if SoundSynth.step(0.3, 0).data != SoundSynth.step(0.3, 0).data:
		return "相同參數的結果不同"
	return ""


func test_play_level_spreads_work_and_serves_footsteps() -> String:
	var audio: AmbientAudio = AmbientAudio.new()
	audio.footstep("floor")
	audio.play_level(LevelData.level("L0"))
	var jobs: int = audio._jobs.size()
	audio._process(0.0)
	var remaining: int = audio._jobs.size()
	_drain(audio)
	audio.footstep("floor")
	audio.footstep("water")
	var floor_stream: AudioStream = audio._voices[0].stream
	var water_stream: AudioStream = audio._voices[1].stream
	var hum: AudioStream = audio._hum.stream
	var hum_db: float = audio._hum.volume_db
	audio.play_level({})
	_drain(audio)
	var cached: bool = audio._hum.stream == hum
	audio.free()
	if remaining != jobs - 1:
		return "一個影格應只處理一個工作"
	if floor_stream == null or water_stream == null or floor_stream == water_stream:
		return "地面與水面應使用不同腳步聲"
	if not is_equal_approx(hum_db, float(LevelData.level("L0")["theme"]["hum_db"])):
		return "沒有套用 hum_db"
	if not cached:
		return "相同參數應沿用快取，且缺 theme 時用預設值"
	return ""


func test_reverb_adds_a_tail() -> String:
	var dry: AudioStreamWAV = SoundSynth.step(1.0, 0)
	var wet: AudioStreamWAV = SoundSynth.step(1.0, 0, 0.9)
	if dry.data != SoundSynth.step(1.0, 0, 0.0).data:
		return "reverb 0 應與原本相同"
	if wet.get_length() < dry.get_length() + 1.0:
		return "長殘響應該多出 1 秒以上"
	var samples: PackedFloat32Array = _samples(wet)
	var tail: float = 0.0
	for i: int in range(int(0.3 * wet.mix_rate), int(0.5 * wet.mix_rate)):
		tail = maxf(tail, absf(samples[i]))
	if tail < 0.005:
		return "原聲結束後聽不到餘音"
	if samples[samples.size() - 1] != 0.0:
		return "尾端要歸零"
	return ""


func test_event_sounds_are_one_shots() -> String:
	for sound: String in EventSynth.NAMES:
		for variant: int in EventSynth.VARIANTS:
			var stream: AudioStreamWAV = EventSynth.make(sound, variant, 0.0)
			var samples: PackedFloat32Array = _samples(stream)
			if stream.loop_mode != AudioStreamWAV.LOOP_DISABLED or samples[samples.size() - 1] != 0.0:
				return "%s 不該循環，尾端要歸零" % sound
			if stream.data != EventSynth.make(sound, variant, 0.0).data:
				return "%s 相同參數的結果不同" % sound
		if EventSynth.make(sound, 0, 0.0).data == EventSynth.make(sound, 1, 0.0).data:
			return "%s 的變化版本相同" % sound
	return ""


func test_event_sounds_are_short() -> String:
	for sound: String in EventSynth.NAMES:
		# 太長的聲音在手機瀏覽器上要合成很久。
		var seconds: float = EventSynth.make(sound, 0, 0.0).get_length()
		if seconds > 6.0:
			return "%s 長達 %.1f 秒" % [sound, seconds]
	return ""


func test_water_loop_is_seamless() -> String:
	var stream: AudioStreamWAV = EventSynth.water()
	var samples: PackedFloat32Array = _samples(stream)
	if stream.loop_mode != AudioStreamWAV.LOOP_FORWARD or stream.loop_end != samples.size():
		return "循環設定錯誤"
	var largest: float = 0.0
	for i: int in range(1, samples.size()):
		largest = maxf(largest, absf(samples[i] - samples[i - 1]))
	if absf(samples[0] - samples[samples.size() - 1]) > largest:
		return "接點有跳動"
	return ""


func test_events_play_and_stop_on_world_change() -> String:
	var audio: AmbientAudio = AmbientAudio.new()
	audio.play_level({"theme": {"water_db": -20, "events": [{"sound": "drip", "db": -12, "gap": [3, 4]}]}})
	_drain(audio)
	var water: AudioStream = audio._water.stream
	var player: AudioStreamPlayer = audio._event_players[0]
	var early: AudioStream = player.stream
	audio._process(AmbientAudio.FIRST_DELAY.y)
	var played: AudioStream = player.stream
	var wait: float = audio._events[0]["wait"]
	var length: float = 0.0 if played == null else played.get_length()
	audio.play_level({})
	_drain(audio)
	var left: bool = audio._water.stream != null or player.stream != null or not audio._events.is_empty()
	audio.free()
	if water == null:
		return "沒有水聲"
	if early != null or played == null:
		return "應在進入世界幾秒後才傳來第一聲"
	if wait < length + 3.0 or wait > length + 4.0:
		return "下一次應在放完後再安靜 gap 秒"
	if left:
		return "換世界後舊的聲音沒有清掉"
	return ""


func test_ball_pit_has_its_own_footsteps() -> String:
	var audio: AmbientAudio = AmbientAudio.new()
	audio.play_level({})
	_drain(audio)
	var eager: bool = audio._steps.has("balls")
	audio.footstep("balls")
	var queued: int = audio._jobs.size()
	audio.footstep("balls")
	var queued_again: int = audio._jobs.size()
	_drain(audio)
	var streams: Array[AudioStream] = []
	for surface: String in ["floor", "water", "balls"]:
		var voice: AudioStreamPlayer = audio._voices[audio._next_voice]
		audio.footstep(surface)
		streams.append(voice.stream)
	var ball_streams: Array = audio._steps["balls"]
	var is_balls: bool = streams[2] in ball_streams
	audio.play_level({})
	var reset: bool = not audio._steps.has("balls")
	audio.free()
	if eager or queued != AmbientAudio.STEP_VARIANTS or queued_again != queued or not reset:
		return "球池腳步應在第一次踩到時才合成，且只排一次"
	if not is_balls or streams[2] == streams[0] or streams[2] == streams[1]:
		return "球池應有自己的腳步聲"
	var samples: PackedFloat32Array = _samples(streams[2])
	if (streams[2] as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED or samples[samples.size() - 1] != 0.0:
		return "腳步聲不該循環，尾端要歸零"
	if SoundSynth.balls(0).data == SoundSynth.balls(1).data or SoundSynth.balls(0).data != SoundSynth.balls(0).data:
		return "變化版本應不同，相同參數應相同"
	return ""


func test_wind_loop_is_seamless() -> String:
	var stream: AudioStreamWAV = EventSynth.wind()
	var samples: PackedFloat32Array = _samples(stream)
	if stream.loop_mode != AudioStreamWAV.LOOP_FORWARD or stream.loop_end != samples.size():
		return "循環設定錯誤"
	var largest: float = 0.0
	for i: int in range(1, samples.size()):
		largest = maxf(largest, absf(samples[i] - samples[i - 1]))
	if absf(samples[0] - samples[samples.size() - 1]) > largest:
		return "接點有跳動"
	return ""


func test_wind_only_where_set_and_stops_on_world_change() -> String:
	var audio: AmbientAudio = AmbientAudio.new()
	audio.play_level({})
	_drain(audio)
	var silent: bool = audio._wind.stream == null
	audio.play_level({"theme": {"wind_db": -15}})
	_drain(audio)
	var blowing: bool = audio._wind.stream != null and is_equal_approx(audio._wind.volume_db, -15.0)
	audio.play_level({})
	var stopped: bool = audio._wind.stream == null
	audio.free()
	if not silent:
		return "沒寫 wind_db 不該有風"
	if not blowing:
		return "沒有風聲或音量沒套用"
	if not stopped:
		return "換世界後風聲沒有停"
	return ""
