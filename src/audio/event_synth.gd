class_name EventSynth
extends RefCounted
## 各世界偶爾從遠處傳來的聲音（滴水、管線震動、鐘聲、儀器聲、電梯到站鈴、蟲鳴），以及水面與風的循環聲。

const RATE: int = SoundSynth.LOOP_RATE
const VARIANTS: int = 3
const WATER_SECONDS: float = 6.0
## 風的循環要長一點，陣風的起伏才不會一聽就知道在重複。
const WIND_SECONDS: float = 8.0
## data/levels 的 theme.events 可用的 sound
const NAMES: Array[String] = ["drip", "knock", "bell", "beep", "elevator", "insect"]
## 學校鐘聲：完整的一句、最後一音走低、少了最後一音。熟悉卻錯誤。
const CHIMES: Array[Array] = [
	[440.0, 349.23, 392.0, 261.63],
	[440.0, 349.23, 392.0, 246.94],
	[440.0, 349.23, 392.0],
]
## 鐘聲的泛音：x 頻率倍數、y 音量、z 衰減速度
const PARTIALS: Array[Vector3] = [Vector3(1.0, 1.0, 1.8), Vector3(2.0, 0.35, 2.8), Vector3(3.01, 0.18, 4.0)]
## 電梯到站鈴的泛音（格式同 PARTIALS）
const DING_PARTIALS: Array[Vector3] = [Vector3(1.0, 1.0, 2.2), Vector3(2.76, 0.3, 4.5), Vector3(4.07, 0.08, 7.0)]
## 電梯到站鈴：每一段是 [開始秒數, 頻率]。一聲叮、叮咚、隔一下又叮一聲。
const DINGS: Array[Array] = [
	[[0.0, 783.99]],
	[[0.0, 783.99], [0.6, 622.25]],
	[[0.0, 783.99], [1.3, 783.99]],
]
## 儀器聲：每一段是 [開始秒數, 長度秒數]。規律、漏一拍、最後拉長。
const BEEPS: Array[Array] = [
	[[0.0, 0.11], [1.1, 0.11], [2.2, 0.11], [3.3, 0.11]],
	[[0.0, 0.11], [1.1, 0.11], [3.3, 0.11], [4.4, 0.11]],
	[[0.0, 0.11], [1.1, 0.11], [2.2, 0.11], [3.3, 1.6]],
]


static func make(sound: String, variant: int, reverb: float) -> AudioStreamWAV:
	var samples: PackedFloat32Array
	var rate: int = RATE
	match sound:
		"drip":
			samples = _drip(variant)
		"knock":
			samples = _knock(variant)
		"bell":
			samples = _bell(variant)
		"beep":
			samples = _beep(variant)
		"elevator":
			samples = _elevator(variant)
		"insect":
			# 蟲鳴在 4 kHz 上下，低取樣率會多出刺耳的雜音。
			rate = SoundSynth.STEP_RATE
			samples = _insect(variant, rate)
		_:
			push_error("未知的聲音：%s" % sound)
			return null
	return SoundSynth._wav(SoundSynth.add_reverb(samples, rate, reverb), rate, 0.8, false)


## 水輕輕拍打池緣。兩組週期不同的起伏，加上零星的氣泡聲。
static func water() -> AudioStreamWAV:
	var rng: RandomNumberGenerator = SoundSynth._rng(["water"])
	var count: int = int(RATE * WATER_SECONDS)
	var fade: int = RATE / 2
	var samples: PackedFloat32Array = SoundSynth._buffer(RATE, WATER_SECONDS)
	samples.resize(count + fade)
	var fast: float = 0.0
	var slow: float = 0.0
	for i: int in samples.size():
		# 起伏的週期整除循環長度，接點兩側才一致。
		var cycle: float = TAU * float(i % count) / count
		var noise: float = rng.randf_range(-1.0, 1.0)
		fast += (noise - fast) * 0.22
		slow += (noise - slow) * 0.03
		var big: float = maxf(sin(cycle * 2.0), 0.0)
		var small: float = maxf(sin(cycle * 5.0 + 1.7), 0.0)
		samples[i] = (fast - slow) * (0.2 + 0.5 * big * big + 0.35 * pow(small, 4.0))
	for i: int in fade:
		var w: float = float(i) / fade
		samples[i] = samples[i] * sqrt(w) + samples[count + i] * sqrt(1.0 - w)
	samples.resize(count)
	for bubble: int in 12:
		var start: int = int(rng.randf_range(0.0, WATER_SECONDS - 0.2) * RATE)
		_plink(samples, start, rng.randf_range(300.0, 750.0), rng.randf_range(0.04, 0.12))
	return SoundSynth._wav(samples, RATE, 0.7, true)


## 空曠處的風：帶通雜訊的音高與音量跟著陣風起伏，風大時多一點呼嘯。
static func wind() -> AudioStreamWAV:
	var rng: RandomNumberGenerator = SoundSynth._rng(["wind"])
	var count: int = int(RATE * WIND_SECONDS)
	var fade: int = RATE / 2
	var samples: PackedFloat32Array = SoundSynth._buffer(RATE, WIND_SECONDS)
	samples.resize(count + fade)
	# 兩個共振濾波器：x 是低通狀態、y 是帶通狀態。
	var body: Vector2 = Vector2.ZERO
	var whistle: Vector2 = Vector2.ZERO
	var gust: float = 0.0
	var body_f: float = 0.0
	var whistle_f: float = 0.0
	for i: int in samples.size():
		if i % 64 == 0:
			# 起伏的週期整除循環長度，接點兩側才一致。
			var cycle: float = TAU * float(i % count) / count
			gust = clampf(0.5 + 0.35 * sin(cycle) + 0.2 * sin(cycle * 3.0 + 2.0), 0.0, 1.0)
			body_f = 2.0 * sin(PI * (280.0 + 420.0 * gust) / RATE)
			whistle_f = 2.0 * sin(PI * (700.0 + 500.0 * gust) / RATE)
		var noise: float = rng.randf_range(-1.0, 1.0)
		body.x += body_f * body.y
		body.y += body_f * (noise - body.x - 0.7 * body.y)
		whistle.x += whistle_f * whistle.y
		whistle.y += whistle_f * (noise - whistle.x - 0.08 * whistle.y)
		samples[i] = body.y * (0.25 + 0.75 * gust * gust) + whistle.y * 0.09 * gust * gust * gust
	for i: int in fade:
		var w: float = float(i) / fade
		samples[i] = samples[i] * sqrt(w) + samples[count + i] * sqrt(1.0 - w)
	samples.resize(count)
	return SoundSynth._wav(samples, RATE, 0.7, true)


## 一顆水滴：音高很快上揚的短音。
static func _plink(samples: PackedFloat32Array, start: int, freq: float, loud: float) -> void:
	var phase: float = 0.0
	for i: int in mini(int(0.12 * RATE), samples.size() - start):
		var t: float = float(i) / RATE
		phase += TAU * freq * (1.0 + t * 7.0) / RATE
		samples[start + i] += sin(phase) * exp(-t * 40.0) * minf(t / 0.002, 1.0) * loud


static func _drip(variant: int) -> PackedFloat32Array:
	var rng: RandomNumberGenerator = SoundSynth._rng(["drip", variant])
	var samples: PackedFloat32Array = SoundSynth._buffer(RATE, 0.5)
	_plink(samples, 0, rng.randf_range(700.0, 1300.0), 1.0)
	# 有些水滴後面跟著一顆小的。
	if variant > 0:
		_plink(samples, int(rng.randf_range(0.14, 0.3) * RATE), rng.randf_range(900.0, 1600.0), 0.4)
	return samples


## 管線悶響：低沉的撞擊加上金屬餘音。手機喇叭放不出太低的頻率，靠餘音讓人聽見。
static func _knock(variant: int) -> PackedFloat32Array:
	var rng: RandomNumberGenerator = SoundSynth._rng(["knock", variant])
	var samples: PackedFloat32Array = SoundSynth._buffer(RATE, 1.6)
	var start: int = 0
	for hit: int in variant + 1:
		var loud: float = rng.randf_range(0.6, 1.0)
		var low: float = rng.randf_range(55.0, 75.0)
		for i: int in mini(int(0.8 * RATE), samples.size() - start):
			var t: float = float(i) / RATE
			var thump: float = sin(TAU * low * t) * exp(-t * 7.0)
			var ring: float = 0.6 * sin(TAU * 187.0 * t) * exp(-t * 5.0) + 0.4 * sin(TAU * 431.0 * t) * exp(-t * 8.0) + 0.22 * sin(TAU * 713.0 * t) * exp(-t * 12.0)
			samples[start + i] += (0.6 * thump + 1.4 * ring) * loud * minf(t / 0.004, 1.0)
		start += int(rng.randf_range(0.2, 0.42) * RATE)
	return samples


static func _bell(variant: int) -> PackedFloat32Array:
	const SPACING: float = 0.75
	const RING: float = 1.8
	var notes: Array = CHIMES[variant % CHIMES.size()]
	var samples: PackedFloat32Array = SoundSynth._buffer(RATE, SPACING * (notes.size() - 1) + RING)
	for n: int in notes.size():
		_strike(samples, int(n * SPACING * RATE), notes[n], PARTIALS, RING)
	return samples


## 敲一個有泛音、慢慢衰減的金屬音。
static func _strike(samples: PackedFloat32Array, start: int, freq: float, partials: Array[Vector3], ring: float) -> void:
	for partial: Vector3 in partials:
		var step: float = TAU * freq * partial.x / RATE
		for i: int in mini(int(ring * RATE), samples.size() - start):
			var t: float = float(i) / RATE
			# 尾端拉到零，音符之間才不會有喀聲。
			var envelope: float = exp(-t * partial.z) * minf(t / 0.008, 1.0) * minf((ring - t) / 0.2, 1.0)
			samples[start + i] += sin(step * i) * envelope * partial.y


## 很遠的電梯到站鈴：高音被距離吃掉一些。
static func _elevator(variant: int) -> PackedFloat32Array:
	const RING: float = 2.0
	var notes: Array = DINGS[variant % DINGS.size()]
	var samples: PackedFloat32Array = SoundSynth._buffer(RATE, float(notes[notes.size() - 1][0]) + RING)
	for note: Array in notes:
		_strike(samples, int(float(note[0]) * RATE), note[1], DING_PARTIALS, RING)
	var low: float = 0.0
	for i: int in samples.size():
		low += (samples[i] - low) * 0.5
		samples[i] = low
	return samples


## 蟲鳴：一隻蟋蟀、兩隻此起彼落、一段紡織娘的長鳴。
static func _insect(variant: int, rate: int) -> PackedFloat32Array:
	var rng: RandomNumberGenerator = SoundSynth._rng(["insect", variant])
	var samples: PackedFloat32Array = SoundSynth._buffer(rate, 3.6)
	if variant % 3 == 2:
		var freq: float = rng.randf_range(3000.0, 3400.0)
		for i: int in samples.size():
			var t: float = float(i) / rate
			var pulse: float = maxf(sin(TAU * 28.0 * t), 0.0)
			var swell: float = minf(t / 1.2, 1.0) * clampf((3.6 - t) / 0.6, 0.0, 1.0)
			samples[i] = sin(TAU * freq * t) * pulse * pulse * swell
		return samples
	for cricket: int in variant % 3 + 1:
		var freq: float = rng.randf_range(3900.0, 4500.0)
		var period: float = rng.randf_range(0.4, 0.6)
		var loud: float = 1.0 if cricket == 0 else 0.5
		var chirp: float = cricket * period * 0.5
		while chirp + 0.1 < 3.6:
			# 每一聲是三下很短的摩擦。
			for pulse: int in 3:
				var start: int = int((chirp + pulse * 0.03) * rate)
				var length: int = int(0.018 * rate)
				for i: int in mini(length, samples.size() - start):
					samples[start + i] += sin(TAU * freq * i / rate) * sin(PI * i / length) * loud
			chirp += period * rng.randf_range(0.95, 1.08)
	return samples


static func _beep(variant: int) -> PackedFloat32Array:
	const HZ: float = 940.0
	var notes: Array = BEEPS[variant % BEEPS.size()]
	var last: Array = notes[notes.size() - 1]
	var samples: PackedFloat32Array = SoundSynth._buffer(RATE, float(last[0]) + float(last[1]))
	for note: Array in notes:
		var start: int = int(float(note[0]) * RATE)
		var length: float = note[1]
		for i: int in mini(int(length * RATE), samples.size() - start):
			var t: float = float(i) / RATE
			var envelope: float = minf(t / 0.005, 1.0) * clampf((length - t) / 0.02, 0.0, 1.0)
			samples[start + i] = (sin(TAU * HZ * t) + 0.15 * sin(TAU * HZ * 2.0 * t)) * envelope
	return samples
