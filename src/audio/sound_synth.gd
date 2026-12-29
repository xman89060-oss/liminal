class_name SoundSynth
extends RefCounted
## 用程式合成聲音。一律輸出 AudioStreamWAV：網頁預設的 Sample 播放模式不支援即時產生的串流。

const LOOP_RATE: int = 11025
const STEP_RATE: int = 22050
const LOOP_SECONDS: float = 2.0


static func hum(hum_hz: float) -> AudioStreamWAV:
	# 頻率取 1/LOOP_SECONDS 的整數倍，循環接點才不會爆音。
	var base: float = snappedf(hum_hz, 1.0 / LOOP_SECONDS)
	var rng: RandomNumberGenerator = _rng(["hum"])
	var samples: PackedFloat32Array = _buffer(LOOP_RATE, LOOP_SECONDS)
	for i: int in samples.size():
		var t: float = float(i) / LOOP_RATE
		var phase: float = TAU * base * t
		var tone: float = sin(phase) + 0.5 * sin(phase * 2.0) + 0.3 * sin(phase * 3.0) + 0.12 * sin(phase * 7.0)
		var wobble: float = 1.0 + 0.12 * sin(TAU * 0.5 * t) + 0.06 * sin(TAU * 1.5 * t)
		# 每個波峰帶一點雜訊，聽起來才像老舊燈管而不是純音。
		var buzz: float = rng.randf_range(-1.0, 1.0) * pow(absf(sin(phase)), 8.0)
		samples[i] = tone * wobble + buzz * 0.25
	return _wav(samples, LOOP_RATE, 0.8, true)


## 低通雜訊，當作空曠室內的底噪。
static func air() -> AudioStreamWAV:
	var rng: RandomNumberGenerator = _rng(["air"])
	var samples: PackedFloat32Array = _buffer(LOOP_RATE, LOOP_SECONDS)
	var count: int = samples.size()
	var fade: int = LOOP_RATE / 4
	samples.resize(count + fade)
	var low: float = 0.0
	for i: int in samples.size():
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.06
		samples[i] = low
	# 多算的尾段疊回開頭，循環時前後才接得上。
	for i: int in fade:
		var w: float = float(i) / fade
		samples[i] = samples[i] * sqrt(w) + samples[count + i] * sqrt(1.0 - w)
	samples.resize(count)
	return _wav(samples, LOOP_RATE, 0.7, true)


## hardness：0 是地毯（悶），1 是磁磚（脆）。
static func step(hardness: float, variant: int) -> AudioStreamWAV:
	var hard: float = clampf(hardness, 0.0, 1.0)
	var rng: RandomNumberGenerator = _rng(["step", variant])
	var samples: PackedFloat32Array = _buffer(STEP_RATE, 0.16)
	var cutoff: float = lerpf(0.05, 0.5, hard) * rng.randf_range(0.85, 1.15)
	var decay: float = lerpf(28.0, 45.0, hard)
	var thud_hz: float = rng.randf_range(60.0, 90.0)
	var low: float = 0.0
	for i: int in samples.size():
		var t: float = float(i) / STEP_RATE
		low += (rng.randf_range(-1.0, 1.0) - low) * cutoff
		var thud: float = sin(TAU * thud_hz * t) * exp(-t * 35.0)
		samples[i] = (low * exp(-t * decay) * 2.0 + thud * 0.5) * minf(t / 0.004, 1.0)
	return _wav(samples, STEP_RATE, 0.8, false)


static func splash(variant: int) -> AudioStreamWAV:
	var rng: RandomNumberGenerator = _rng(["splash", variant])
	var samples: PackedFloat32Array = _buffer(STEP_RATE, 0.45)
	var fast: float = 0.0
	var slow: float = 0.0
	for i: int in samples.size():
		var t: float = float(i) / STEP_RATE
		var noise: float = rng.randf_range(-1.0, 1.0)
		fast += (noise - fast) * 0.35
		slow += (noise - slow) * 0.04
		samples[i] = (fast - slow) * exp(-t * 11.0) * minf(t / 0.02, 1.0)
	# 幾顆音高上揚的氣泡聲，讓它聽起來是水而不是沙子。
	for bubble: int in 3:
		var start: int = int(rng.randf_range(0.03, 0.25) * STEP_RATE)
		var freq: float = rng.randf_range(350.0, 700.0)
		var phase: float = 0.0
		for i: int in mini(int(0.08 * STEP_RATE), samples.size() - start):
			var t: float = float(i) / STEP_RATE
			phase += TAU * freq * (1.0 + t * 8.0) / STEP_RATE
			samples[start + i] += sin(phase) * exp(-t * 45.0) * minf(t / 0.003, 1.0) * 0.15
	return _wav(samples, STEP_RATE, 0.7, false)


static func _rng(key: Array) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(key)
	return rng


static func _buffer(rate: int, seconds: float) -> PackedFloat32Array:
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(int(rate * seconds))
	return samples


static func _wav(samples: PackedFloat32Array, rate: int, peak: float, loop: bool) -> AudioStreamWAV:
	var loudest: float = 0.001
	for value: float in samples:
		loudest = maxf(loudest, absf(value))
	var gain: float = peak / loudest
	var count: int = samples.size()
	# 單次播放的聲音在尾端淡出，避免截斷的喀聲。
	var release: int = 0 if loop else rate / 100
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	for i: int in count:
		var value: float = samples[i] * gain
		if i >= count - release:
			value *= float(count - 1 - i) / release
		data.encode_s16(i * 2, int(value * 32767.0))
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = count
	return stream
