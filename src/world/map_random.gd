class_name MapRandom
extends RefCounted
## 由座標建立可重現的亂數。不用內建 hash()，避免 Godot 改版後同一個種子變成不同地圖。


static func rng(parts: Array) -> RandomNumberGenerator:
	var result: RandomNumberGenerator = RandomNumberGenerator.new()
	result.seed = mix(parts)
	return result


## 只接受 int 與 String。
static func mix(parts: Array) -> int:
	var h: int = 0x1F83D9ABFB41BD6B
	for part: Variant in parts:
		if part is String:
			for byte: int in part.to_utf8_buffer():
				h = _step(h, byte)
		else:
			h = _step(h, int(part))
	return h


static func shuffled(items: Array, random: RandomNumberGenerator) -> Array:
	var result: Array = items.duplicate()
	for i: int in range(result.size() - 1, 0, -1):
		var j: int = random.randi_range(0, i)
		var held: Variant = result[i]
		result[i] = result[j]
		result[j] = held
	return result


## 依權重抽出索引；總和為 0 時回傳 -1。
static func weighted(weights: PackedFloat32Array, random: RandomNumberGenerator) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += w
	if total <= 0.0:
		return -1
	var pick: float = random.randf() * total
	var last: int = -1
	for i: int in weights.size():
		if weights[i] <= 0.0:
			continue
		last = i
		pick -= weights[i]
		if pick < 0.0:
			return i
	return last


static func _step(h: int, value: int) -> int:
	h = (h ^ value) * 0x2545F4914F6CDD1D
	h ^= (h >> 29) & 0x7FFFFFFFF
	h *= 0x1B03738712FAD5C9
	return h ^ ((h >> 32) & 0xFFFFFFFF)
