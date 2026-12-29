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
