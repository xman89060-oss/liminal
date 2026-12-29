class_name EventSynth
extends RefCounted
## 各世界偶爾從遠處傳來的聲音（滴水、管線震動、鐘聲、儀器聲），以及水面的循環聲。

const RATE: int = SoundSynth.LOOP_RATE
const VARIANTS: int = 3
const WATER_SECONDS: float = 6.0
## data/levels 的 theme.events 可用的 sound
const NAMES: Array[String] = ["drip", "knock", "bell", "beep"]
## 學校鐘聲：完整的一句、最後一音走低、少了最後一音。熟悉卻錯誤。
const CHIMES: Array[Array] = [
	[440.0, 349.23, 392.0, 261.63],
	[440.0, 349.23, 392.0, 246.94],
	[440.0, 349.23, 392.0],
]
## 鐘聲的泛音：x 頻率倍數、y 音量、z 衰減速度
const PARTIALS: Array[Vector3] = [Vector3(1.0, 1.0, 1.8), Vector3(2.0, 0.35, 2.8), Vector3(3.01, 0.18, 4.0)]
## 儀器聲：每一段是 [開始秒數, 長度秒數]。規律、漏一拍、最後拉長。
const BEEPS: Array[Array] = [
	[[0.0, 0.11], [1.1, 0.11], [2.2, 0.11], [3.3, 0.11]],
	[[0.0, 0.11], [1.1, 0.11], [3.3, 0.11], [4.4, 0.11]],
	[[0.0, 0.11], [1.1, 0.11], [2.2, 0.11], [3.3, 1.6]],
]


static func make(sound: String, variant: int, reverb: float) -> AudioStreamWAV:
	var samples: PackedFloat32Array
	match sound:
		"drip":
			samples = _drip(variant)
		"knock":
			samples = _knock(variant)
		"bell":
			samples = _bell(variant)
		"beep":
			samples = _beep(variant)
		_:
			push_error("未知的聲音：%s" % sound)
			return null
	return SoundSynth._wav(SoundSynth.add_reverb(samples, RATE, reverb), RATE, 0.8, false)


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
		var start: int = int(n * SPACING * RATE)
		for partial: Vector3 in PARTIALS:
			var step: float = TAU * float(notes[n]) * partial.x / RATE
			for i: int in mini(int(RING * RATE), samples.size() - start):
				var t: float = float(i) / RATE
				# 尾端拉到零，音符之間才不會有喀聲。
				var envelope: float = exp(-t * partial.z) * minf(t / 0.008, 1.0) * minf((RING - t) / 0.2, 1.0)
				samples[start + i] += sin(step * i) * envelope * partial.y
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
