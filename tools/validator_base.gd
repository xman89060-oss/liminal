extends RefCounted
## data/ 驗證器共用的錯誤清單與欄位檢查。只回傳錯誤，不列印。

const DIRS: Array[String] = ["N", "E", "S", "W"]
const EPSILON: float = 0.001

var errors: Array[String] = []


func _check_keys(data: Dictionary, required: Array, allowed: Array, where: String) -> bool:
	var ok: bool = true
	for key: String in required:
		if not data.has(key):
			errors.append("%s: 缺少 %s" % [where, key])
			ok = false
	for key: String in data:
		if not key in allowed:
			errors.append("%s: 未知欄位 %s" % [where, key])
	return ok


func _check_sockets(sockets: Array, width: int, depth: int, id: String, registry: Dictionary) -> void:
	if sockets.is_empty():
		errors.append("%s: 至少需要一個 socket" % id)
	var seen: Dictionary = {}
	for raw: Variant in sockets:
		var parts: PackedStringArray = str(raw).split(",")
		if not raw is String or parts.size() < 3 or parts.size() > 4 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or not parts[2] in DIRS:
			errors.append("%s: socket 格式錯誤 %s" % [id, raw])
			continue
		var x: int = parts[0].to_int()
		var z: int = parts[1].to_int()
		var dir: String = parts[2]
		var inside: bool = x >= 0 and x < width and z >= 0 and z < depth
		var on_edge: bool = (dir == "N" and z == 0) or (dir == "S" and z == depth - 1) or (dir == "W" and x == 0) or (dir == "E" and x == width - 1)
		if not inside or not on_edge:
			errors.append("%s: socket 不在外緣 %s" % [id, raw])
		if parts.size() == 4 and not parts[3] in registry.get("socket_types", []):
			errors.append("%s: 未知 socket 類型 %s" % [id, parts[3]])
		var key: String = "%d,%d,%s" % [x, z, dir]
		if seen.has(key):
			errors.append("%s: socket 重複 %s" % [id, key])
		seen[key] = true


func _is_number(value: Variant) -> bool:
	return value is int or value is float


## JSON 的整數會被讀成 float，因此以數值判斷。
func _is_int(value: Variant) -> bool:
	return _is_number(value) and float(value) == floorf(value)


func _is_int_pair(value: Variant, low: int, high: int) -> bool:
	if not value is Array or value.size() != 2:
		return false
	for item: Variant in value:
		if not _is_int(item) or item < low or item > high:
			return false
	return true


func _is_rect(value: Variant, size: Vector2i) -> bool:
	if not value is Array or value.size() != 4 or not value.all(_is_number):
		return false
	return value[0] >= 0 and value[1] >= 0 and value[2] > 0 and value[3] > 0 \
		and value[0] + value[2] <= size.x + EPSILON and value[1] + value[3] <= size.y + EPSILON


func _is_positive(value: Variant) -> bool:
	return _is_number(value) and value > 0


func _is_rate(value: Variant) -> bool:
	return _is_number(value) and value >= 0 and value <= 1


func _is_color(value: Variant) -> bool:
	return value is String and value.begins_with("#") and Color.html_is_valid(value)


func _is_multi(decks: Dictionary) -> bool:
	if decks.is_empty():
		return false
	return decks["min"] == null or decks["max"] == null or decks["min"] != decks["max"]
