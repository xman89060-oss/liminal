class_name SoundSynth
extends RefCounted
## 用程式合成聲音。一律輸出 AudioStreamWAV：網頁預設的 Sample 播放模式不支援即時產生的串流。

const LOOP_RATE: int = 11025
const STEP_RATE: int = 22050
const LOOP_SECONDS: float = 2.0
const MAX_REVERB_SECONDS: float = 2.8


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


## hardness：0 是地毯（悶），1 是磁磚（脆）。reverb：0 沒有殘響，1 是最長的殘響。
static func step(hardness: float, variant: int, reverb: float = 0.0) -> AudioStreamWAV:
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
	return _wav(add_reverb(samples, STEP_RATE, reverb), STEP_RATE, 0.8, false)


static func splash(variant: int, reverb: float = 0.0) -> AudioStreamWAV:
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
	return _wav(add_reverb(samples, STEP_RATE, reverb), STEP_RATE, 0.7, false)


## 踩進球池：塑膠球互相摩擦的沙沙聲，加上一串空心的碰撞聲。
static func balls(variant: int, reverb: float = 0.0) -> AudioStreamWAV:
	var rng: RandomNumberGenerator = _rng(["balls", variant])
	var samples: PackedFloat32Array = _buffer(STEP_RATE, 0.5)
	var fast: float = 0.0
	var slow: float = 0.0
	for i: int in samples.size():
		var t: float = float(i) / STEP_RATE
		var noise: float = rng.randf_range(-1.0, 1.0)
		fast += (noise - fast) * 0.45
		slow += (noise - slow) * 0.12
		samples[i] = (fast - slow) * exp(-t * 9.0) * minf(t / 0.03, 1.0) * 0.5
	for knock: int in 18:
		# 大部分的球在剛踩下去時碰撞，之後零星滾動。
		var at: float = pow(rng.randf(), 1.6) * 0.38
		var start: int = int(at * STEP_RATE)
		var step: float = TAU * rng.randf_range(650.0, 1900.0) / STEP_RATE
		var loud: float = rng.randf_range(0.15, 0.6) * (1.0 - at * 1.8)
		var decay: float = rng.randf_range(160.0, 280.0)
		for i: int in mini(int(0.03 * STEP_RATE), samples.size() - start):
			var t: float = float(i) / STEP_RATE
			samples[start + i] += sin(step * i) * exp(-t * decay) * minf(t / 0.001, 1.0) * loud
	return _wav(add_reverb(samples, STEP_RATE, reverb), STEP_RATE, 0.7, false)


## 把殘響直接算進取樣裡：網頁的 Sample 播放模式不支援音訊匯流排效果。
## 回傳的長度比輸入長，多出來的是餘音。amount 為 0 時原樣回傳。
static func add_reverb(dry: PackedFloat32Array, rate: int, amount: float) -> PackedFloat32Array:
	if amount <= 0.0:
		return dry
	var strength: float = minf(amount, 1.0)
	var rt60: float = lerpf(0.3, MAX_REVERB_SECONDS, strength)
	var count: int = dry.size() + int(rt60 * 0.7 * rate)
	var wet: PackedFloat32Array = PackedFloat32Array()
	wet.resize(count)
	wet.fill(0.0)
	# 幾條長短不一的回音線疊加，回授時濾掉一些高頻，聽起來才像硬牆的大空間。
	for delay: float in [0.0437, 0.0571, 0.0677, 0.0793]:
		var line: PackedFloat32Array = _silence(int(delay * rate))
		var gain: float = pow(10.0, -3.0 * delay / rt60)
		var low: float = 0.0
		var at: int = 0
		for i: int in count:
			var out: float = line[at]
			low += (out - low) * 0.55
			line[at] = (dry[i] if i < dry.size() else 0.0) + low * gain
			wet[i] += out
			at = at + 1 if at + 1 < line.size() else 0
	# 全通濾波把回音打散，避免聽到一顆一顆的重複。
	for delay: float in [0.0061, 0.0019]:
		var line: PackedFloat32Array = _silence(int(delay * rate))
		var at: int = 0
		for i: int in count:
			var delayed: float = line[at]
			var mixed: float = wet[i] + delayed * 0.6
			wet[i] = delayed - mixed * 0.6
			line[at] = mixed
			at = at + 1 if at + 1 < line.size() else 0
	var level: float = lerpf(0.12, 0.35, strength)
	for i: int in count:
		wet[i] = wet[i] * level + (dry[i] if i < dry.size() else 0.0)
	return wet


static func _rng(key: Array) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(key)
	return rng


static func _buffer(rate: int, seconds: float) -> PackedFloat32Array:
	return _silence(int(rate * seconds))


static func _silence(count: int) -> PackedFloat32Array:
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	samples.fill(0.0)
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
