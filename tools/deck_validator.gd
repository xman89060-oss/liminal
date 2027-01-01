extends "res://tools/validator_base.gd"
## 層與連通件的資料規則（docs/vertical.md）。

const DECK_KEYS: Array[String] = ["min", "max", "pitch", "link_region", "link_rate", "links", "shaft_rate", "overrides"]
## 上下層之間保留的厚度：房間高度 ≤ pitch − DECK_GAP
const DECK_GAP: float = 1.2
const LINK_SIZE: int = 6
const OPENING_SIDE: float = 1.2
const OPENING_MARGIN: float = 1.0
## 層間坡道水平長 ≥ pitch × 這個值
const DECK_RAMP_RUN: float = 2.2
## 樓梯每段水平長 ≥ pitch / 2 × 這個值
const STAIR_RUN: float = 1.3


## 回傳 false 代表結構壞到無法繼續檢查房間。
func _check_decks(level: Dictionary, where: String, registry: Dictionary) -> bool:
	var at: String = where + " decks"
	var decks: Variant = level["decks"]
	if not decks is Dictionary:
		errors.append("%s: 必須是物件" % at)
		return false
	if not _check_keys(decks, ["min", "max", "pitch"], DECK_KEYS, at):
		return false
	var low: Variant = decks["min"]
	var high: Variant = decks["max"]
	if (low != null and not _is_int(low)) or (high != null and not _is_int(high)):
		errors.append("%s: min、max 必須是整數或 null" % at)
		return false
	if (low != null and low > 0) or (high != null and high < 0):
		errors.append("%s: min～max 必須包含 0 層" % at)
		return false
	var pitch: Variant = decks["pitch"]
	if not _is_number(pitch) or pitch <= 0:
		errors.append("%s: pitch 必須大於 0" % at)
		return false
	if _is_multi(decks):
		if level["height"] > pitch - DECK_GAP + EPSILON:
			errors.append("%s: pitch 至少要是 height + %.1f" % [at, DECK_GAP])
		var region: Variant = decks.get("link_region")
		if not _is_int(region) or region < 1:
			errors.append("%s: link_region 必須是正整數" % at)
		if not _is_rate(decks.get("link_rate")):
			errors.append("%s: link_rate 必須介於 0～1" % at)
		_check_link_weights(decks.get("links"), at, registry)
	if not _is_rate(decks.get("shaft_rate", 0)):
		errors.append("%s: shaft_rate 必須介於 0～1" % at)
	_check_overrides(decks, at)
	return true


func _check_link_weights(links: Variant, at: String, registry: Dictionary) -> void:
	if not links is Dictionary:
		errors.append("%s: 兩層以上需要 links" % at)
		return
	for kind: String in links:
		if kind == "shaft" or not kind in registry.get("link_kinds", []):
			errors.append("%s: links 不可用 %s" % [at, kind])
		elif not _is_number(links[kind]) or links[kind] < 0:
			errors.append("%s: links.%s 必須是 0 以上的權重" % [at, kind])
	if not _is_positive(links.get("ramp")) and not _is_positive(links.get("stairs")):
		errors.append("%s: links 至少要有一種雙向種類（ramp、stairs）" % at)


func _check_overrides(decks: Dictionary, at: String) -> void:
	var overrides: Variant = decks.get("overrides", {})
	if not overrides is Dictionary:
		errors.append("%s: overrides 必須是物件" % at)
		return
	for key: String in overrides:
		var deck: int = key.to_int()
		if not key.is_valid_int() or (decks["min"] != null and deck < decks["min"]) or (decks["max"] != null and deck > decks["max"]):
			errors.append("%s: overrides 的層 %s 不在範圍內" % [at, key])
		var entry: Variant = overrides[key]
		if not entry is Dictionary:
			errors.append("%s: overrides.%s 必須是物件" % [at, key])
			continue
		_check_keys(entry, [], ["light", "tint"], "%s overrides.%s" % [at, key])
		if entry.has("light") and not _is_positive(entry["light"]):
			errors.append("%s: overrides.%s.light 必須大於 0" % [at, key])
		if entry.has("tint") and not _is_color(entry["tint"]):
			errors.append("%s: overrides.%s.tint 必須是 #rrggbb 顏色" % [at, key])


## decks 用到的每一種連通件都要有房間模板。
func _check_link_supply(decks: Dictionary, found: Dictionary, where: String) -> void:
	var needed: Array = []
	if _is_multi(decks) and decks.get("links") is Dictionary:
		for kind: String in decks["links"]:
			if _is_positive(decks["links"][kind]):
				needed.append(kind)
	if _is_positive(decks.get("shaft_rate")):
		needed.append("shaft")
	for kind: String in needed:
		if not found.has(kind):
			errors.append("%s: decks 用到 %s，但沒有這種 link 房間" % [where, kind])


func _check_deck_height(room: Dictionary, level: Dictionary, decks: Dictionary) -> void:
	var limit: float = decks["pitch"] - DECK_GAP + EPSILON
	# level.height 本身超過時已經報過，不再逐房重複
	if level["height"] > limit or level["height"] * room.get("height_scale", 1) <= limit:
		return
	var tags: Array = room.get("tags", [])
	if "passage" in tags or "filler" in tags:
		errors.append("%s: 通道與 filler 房間每層都要出現，高度不可超過 pitch − %.1f" % [room["id"], DECK_GAP])
	elif decks["max"] == null:
		errors.append("%s: 高度超過 pitch − %.1f，層數無限的世界永遠不會出現" % [room["id"], DECK_GAP])


func _check_link(room: Dictionary, level: Dictionary, decks: Dictionary, registry: Dictionary) -> bool:
	var id: String = room["id"]
	var kind: Variant = room["link"]
	if not kind in registry.get("link_kinds", []):
		errors.append("%s: 未知 link %s" % [id, kind])
		return false
	if decks.is_empty():
		errors.append("%s: 世界沒有 decks，不可有 link 房間" % id)
		return false
	var before: int = errors.size()
	var width: int = int(room["footprint"][0])
	var depth: int = int(room["footprint"][1])
	var params: Dictionary = room.get("params", {})
	if kind != "shaft" and not _is_multi(decks):
		errors.append("%s: 只有一層的世界只能放深井" % id)
	if "filler" in room.get("tags", []) or "passage" in room.get("tags", []):
		errors.append("%s: link 房間不可同時是 filler 或 passage" % id)
	if width > LINK_SIZE or depth > LINK_SIZE:
		errors.append("%s: link 房間的寬、深不可超過 %d" % [id, LINK_SIZE])
	if room.get("height_scale", 1) != 1:
		errors.append("%s: link 房間的 height_scale 必須是 1" % id)
	if room.get("layout", "empty") != "empty" or room.has("water") or room.has("relief") or params.has("fixture"):
		errors.append("%s: link 房間的 layout 只能是 empty，且不可有 water、relief 或固定物" % id)
	var ends: Array = [room["sockets"]]
	if room.has("sockets_top"):
		if room["sockets_top"] is Array:
			_check_sockets(room["sockets_top"], width, depth, id, registry)
			ends.append(room["sockets_top"])
		else:
			errors.append("%s: sockets_top 必須是陣列" % id)
	var cell: float = level["cell_size"]
	var pitch: float = decks["pitch"]
	match kind:
		"ramp":
			if width != 2:
				errors.append("%s: ramp 房間的寬必須是 2" % id)
			elif _is_multi(decks) and (depth - 2) * cell < pitch * DECK_RAMP_RUN - EPSILON:
				errors.append("%s: 坡道太短，(深 − 2) × cell_size 要 ≥ pitch × %.1f" % [id, DECK_RAMP_RUN])
			_check_blocked(ends, func(x: int, z: int) -> bool: return x == 0 and z >= 1 and z <= depth - 2, id)
		"stairs":
			if width != 3 or not depth in [3, 4]:
				errors.append("%s: stairs 房間的 footprint 必須是 [3, 3] 或 [3, 4]" % id)
			elif _is_multi(decks) and (depth - 2) * cell < pitch / 2.0 * STAIR_RUN - EPSILON:
				errors.append("%s: 梯段太短，(深 − 2) × cell_size 要 ≥ pitch / 2 × %.1f" % [id, STAIR_RUN])
			_check_blocked(ends, func(x: int, z: int) -> bool: return x < 2 and z >= 1, id)
		_:
			# 開口離邊界夠遠，四周一定繞得過去，所有 socket 自然相連
			if params.has("openings"):
				_check_openings(params["openings"], Vector2i(width, depth), cell, id)
			elif kind == "hole":
				errors.append("%s: hole 房間需要 params.openings" % id)
	return errors.size() == before


func _check_blocked(ends: Array, blocked: Callable, id: String) -> void:
	for sockets: Array in ends:
		for raw: Variant in sockets:
			var parts: PackedStringArray = str(raw).split(",")
			if parts.size() >= 2 and blocked.call(parts[0].to_int(), parts[1].to_int()):
				errors.append("%s: socket %s 開在坡體或梯段上" % [id, raw])


func _check_openings(openings: Variant, size: Vector2i, cell: float, id: String) -> void:
	if not openings is Array or openings.is_empty():
		errors.append("%s: openings 必須是非空陣列" % id)
		return
	for raw: Variant in openings:
		if not _is_rect(raw, size):
			errors.append("%s: openings 必須是房間內的 [x, z, w, d]" % id)
			continue
		if minf(raw[2], raw[3]) * cell < OPENING_SIDE - EPSILON:
			errors.append("%s: 洞的短邊要 ≥ %.1f m" % [id, OPENING_SIDE])
		var nearest: float = minf(minf(raw[0], raw[1]), minf(size.x - raw[0] - raw[2], size.y - raw[1] - raw[3]))
		if nearest * cell < OPENING_MARGIN - EPSILON:
			errors.append("%s: 洞離房間邊界要 ≥ %.1f m" % [id, OPENING_MARGIN])
