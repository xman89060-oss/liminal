extends "res://tools/validator_base.gd"
## 驗證 data/ 的格式與交叉引用。只回傳錯誤，不列印。

const DeckValidator: GDScript = preload("res://tools/deck_validator.gd")
const ReliefValidator: GDScript = preload("res://tools/relief_validator.gd")
const ROOM_KEYS: Array[String] = ["id", "footprint", "sockets", "weight", "rotatable", "layout", "params", "tags", "height_scale", "water", "note", "rules", "entities", "interactions", "relief", "link", "sockets_top"]
const LEVEL_KEYS: Array[String] = ["id", "name", "cell_size", "height", "theme", "border_openings", "border_type", "loop_rate", "vista_rate", "passages", "passage_region", "passage_rate", "escape", "zones", "decks"]
const MAX_FOOTPRINT: int = 8
const CHUNK_CELLS: int = 16

var room_count: int = 0


func validate_dir(root: String) -> Array[String]:
	var registry: Variant = _read(root + "/registry.json")
	var levels: Dictionary = _read_all(root + "/levels")
	var rooms: Dictionary = _read_all(root + "/rooms")
	if registry is Dictionary:
		validate(registry, levels, rooms)
	else:
		errors.append("registry.json: 必須是物件")
	return errors


## levels、rooms 的 key 為樓層 id（即檔名）。
func validate(registry: Dictionary, levels: Dictionary, rooms: Dictionary) -> Array[String]:
	var room_ids: Dictionary = {}
	for level_id: String in rooms:
		_check_level_known(level_id, levels, "rooms")
		if not rooms[level_id] is Array:
			errors.append("rooms/%s: 必須是陣列" % level_id)
			continue
		for room: Variant in rooms[level_id]:
			_check_room(room, level_id, registry, room_ids)
	for level_id: String in levels:
		_check_level(levels[level_id], level_id, levels, rooms.get(level_id, []), registry)
	_check_graph(levels)
	return errors


func _check_level_known(level_id: String, levels: Dictionary, folder: String) -> void:
	if not levels.has(level_id):
		errors.append("%s/%s: 沒有對應的 levels 檔案" % [folder, level_id])


func _check_id(data: Variant, level_id: String, folder: String, seen: Dictionary) -> String:
	if not data is Dictionary or not data.get("id") is String:
		errors.append("%s/%s: 有一筆資料缺少文字 id" % [folder, level_id])
		return ""
	var id: String = data["id"]
	if seen.has(id):
		errors.append("%s: id 重複" % id)
	if not id.begins_with(level_id + "_"):
		errors.append("%s: id 必須以 %s_ 開頭" % [id, level_id])
	seen[id] = true
	return id


func _check_room(room: Variant, level_id: String, registry: Dictionary, seen: Dictionary) -> void:
	var id: String = _check_id(room, level_id, "rooms", seen)
	if id.is_empty() or not _check_keys(room, ["id", "footprint", "sockets"], ROOM_KEYS, id):
		return
	room_count += 1
	for key: String in ["sockets", "tags", "rules", "entities", "interactions"]:
		if not room.get(key, []) is Array:
			errors.append("%s: %s 必須是陣列" % [id, key])
			return
	if not _is_number(room.get("weight", 10)) or room.get("weight", 10) <= 0:
		errors.append("%s: weight 必須大於 0" % id)
	if not _is_number(room.get("height_scale", 1)) or room.get("height_scale", 1) <= 0:
		errors.append("%s: height_scale 必須大於 0" % id)
	if not room.get("rotatable", true) is bool:
		errors.append("%s: rotatable 必須是 true 或 false" % id)
	if not room.get("params", {}) is Dictionary:
		errors.append("%s: params 必須是物件" % id)
	if not room.get("layout", "empty") in registry.get("layouts", []):
		errors.append("%s: 未知 layout %s" % [id, room["layout"]])
	for tag: Variant in room.get("tags", []):
		if not tag in registry.get("tags", []):
			errors.append("%s: 未知 tag %s" % [id, tag])
	var size: Variant = room["footprint"]
	if "passage" in room.get("tags", []) and _is_int_pair(size, 1, MAX_FOOTPRINT) and room["sockets"].any(func(s: Variant) -> bool: return not str(s).ends_with(",door")):
		errors.append("%s: passage 房間的 socket 必須是 door" % id)
	if not _is_int_pair(size, 1, MAX_FOOTPRINT):
		errors.append("%s: footprint 必須是兩個 1～%d 的整數" % [id, MAX_FOOTPRINT])
		return
	_check_sockets(room["sockets"], int(size[0]), int(size[1]), id, registry)


func _check_level(level: Variant, level_id: String, levels: Dictionary, rooms: Variant, registry: Dictionary) -> void:
	var where: String = "levels/%s" % level_id
	if not level is Dictionary:
		errors.append("%s: 必須是物件" % where)
		return
	if not _check_keys(level, LEVEL_KEYS.filter(func(k: String) -> bool: return not k in ["escape", "vista_rate", "decks"]), LEVEL_KEYS, where):
		return
	if level["id"] != level_id:
		errors.append("%s: id 與檔名不同" % where)
	for key: String in ["height", "cell_size"]:
		if not _is_number(level[key]) or level[key] <= 0:
			errors.append("%s: %s 必須大於 0" % [where, key])
	_check_zones(level["zones"], where, registry)
	_check_vertical(level, where, rooms if rooms is Array else [], registry)
	if level["border_type"] == "door" or not level["border_type"] in registry.get("socket_types", []):
		errors.append("%s: border_type 必須是 wide 或 open" % where)
	if not _is_number(level["loop_rate"]) or level["loop_rate"] < 0 or level["loop_rate"] > 1:
		errors.append("%s: loop_rate 必須介於 0～1" % where)
	var vista: Variant = level.get("vista_rate", 0)
	if not _is_number(vista) or vista < 0 or vista > 1:
		errors.append("%s: vista_rate 必須介於 0～1" % where)
	if not _is_number(level["passage_rate"]) or level["passage_rate"] < 0 or level["passage_rate"] > 1:
		errors.append("%s: passage_rate 必須介於 0～1" % where)
	if not _is_int(level["passage_region"]) or level["passage_region"] < 3:
		errors.append("%s: passage_region 必須是 3 以上的整數" % where)
	var openings: Variant = level["border_openings"]
	if not _is_int_pair(openings, 1, CHUNK_CELLS) or openings[0] > openings[1]:
		errors.append("%s: border_openings 必須是 [min, max]，且 min 至少為 1" % where)
	if not level["passages"] is Array:
		errors.append("%s: passages 必須是陣列" % where)
		return
	for passage: Variant in level["passages"]:
		if not passage is Dictionary or not passage.has("to") or not _is_number(passage.get("weight")):
			errors.append("%s: passages 需要 to 與 weight" % where)
		elif not levels.has(passage["to"]):
			errors.append("%s: 通道指向不存在的樓層 %s" % [where, passage["to"]])
	var has_filler: bool = false
	var has_passage: bool = false
	for room: Variant in (rooms if rooms is Array else []):
		if not room is Dictionary or not room.get("tags", []) is Array:
			continue
		has_passage = has_passage or "passage" in room.get("tags", [])
		has_filler = has_filler or _is_valid_filler(room)
	if not has_filler:
		errors.append("%s: 需要一個 1×1、四面可開口、不帶 params 的 filler 房間" % where)
	if not has_passage:
		errors.append("%s: 沒有 passage 房間" % where)


## 天空、層、連通件與高低差（docs/vertical.md、docs/new-worlds.md）。
func _check_vertical(level: Dictionary, where: String, rooms: Array, registry: Dictionary) -> void:
	for key: String in ["height", "cell_size"]:
		if not _is_number(level[key]) or level[key] <= 0:
			return
	var theme: Variant = level["theme"]
	if theme is Dictionary and theme.has("sky") and not _is_color(theme["sky"]):
		errors.append("%s: theme.sky 必須是 #rrggbb 顏色" % where)
	# 子驗證器寫進同一份錯誤清單
	var deck_check: DeckValidator = DeckValidator.new()
	var relief_check: ReliefValidator = ReliefValidator.new()
	deck_check.errors = errors
	relief_check.errors = errors
	var decks: Dictionary = {}
	if level.has("decks"):
		if not deck_check._check_decks(level, where, registry):
			return
		decks = level["decks"]
	var found: Dictionary = {}
	for room: Variant in rooms:
		if not _is_usable_room(room):
			continue
		if ("link" in room.get("tags", [])) != room.has("link"):
			errors.append("%s: tag link 與 link 欄位要一起出現" % room["id"])
		elif room.has("link") and deck_check._check_link(room, level, decks, registry):
			found[room["link"]] = true
		if room.has("sockets_top") and not room.has("link"):
			errors.append("%s: 只有 link 房間可以用 sockets_top" % room["id"])
		if room.has("relief"):
			relief_check._check_relief(room, level, decks, registry)
		if _is_multi(decks):
			deck_check._check_deck_height(room, level, decks)
	deck_check._check_link_supply(decks, found, where)


## 基本欄位已經壞掉的房間在 _check_room 報過了，這裡跳過。
func _is_usable_room(room: Variant) -> bool:
	return room is Dictionary and room.get("id") is String and _is_int_pair(room.get("footprint"), 1, MAX_FOOTPRINT) \
		and room.get("sockets") is Array and room.get("tags", []) is Array and room.get("params", {}) is Dictionary \
		and _is_number(room.get("height_scale", 1))


## 每個世界都要能從 L0 抵達，也要能回到 L0，否則玩家可能永遠卡住。
func _check_graph(levels: Dictionary) -> void:
	if not errors.is_empty() or not levels.has("L0"):
		return
	var forward: Dictionary = {}
	var backward: Dictionary = {}
	var escapes: int = 0
	for id: String in levels:
		escapes += int(levels[id].get("escape", false))
		for passage: Dictionary in levels[id]["passages"]:
			forward.get_or_add(id, []).append(passage["to"])
			backward.get_or_add(passage["to"], []).append(id)
	var reachable: Dictionary = _reach(forward)
	var returnable: Dictionary = _reach(backward)
	for id: String in levels:
		if not reachable.has(id):
			errors.append("levels/%s: 從 L0 走不到" % id)
		if not returnable.has(id):
			errors.append("levels/%s: 回不到 L0" % id)
	if escapes == 0:
		errors.append("levels: 至少一個世界要設定 escape")
	if levels.size() < 5:
		errors.append("levels: 至少需要 5 個世界才能放四條線索")


func _reach(links: Dictionary) -> Dictionary:
	var seen: Dictionary = {"L0": true}
	var queue: Array = ["L0"]
	while not queue.is_empty():
		for next: String in links.get(queue.pop_back(), []):
			if not seen.has(next):
				seen[next] = true
				queue.append(next)
	return seen


func _check_zones(zones: Variant, where: String, registry: Dictionary) -> void:
	if not zones is Array or zones.is_empty():
		errors.append("%s: zones 至少需要一個區域" % where)
		return
	for zone: Variant in zones:
		if not zone is Dictionary or not zone.get("id") is String or not _is_number(zone.get("weight")) or zone["weight"] <= 0:
			errors.append("%s: zones 需要 id 與大於 0 的 weight" % where)
			continue
		_check_keys(zone, [], ["id", "weight", "light", "bias"], "%s 區域 %s" % [where, zone["id"]])
		for tag: String in zone.get("bias", {}):
			if not tag in registry.get("tags", []):
				errors.append("%s 區域 %s: 未知 tag %s" % [where, zone["id"], tag])


func _is_valid_filler(room: Dictionary) -> bool:
	if not "filler" in room.get("tags", []) or room.has("params"):
		return false
	if not _is_int_pair(room.get("footprint"), 1, 1) or not room.get("sockets") is Array:
		return false
	for dir: String in DIRS:
		if not room["sockets"].any(func(s: Variant) -> bool: return str(s) in ["0,0,%s" % dir, "0,0,%s,wide" % dir]):
			return false
	return true


func _read_all(dir: String) -> Dictionary:
	var result: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() == "json":
			result[file.get_basename()] = _read(dir + "/" + file)
	return result


func _read(path: String) -> Variant:
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s:%d: JSON 錯誤 %s" % [path, json.get_error_line() + 1, json.get_error_message()])
		return null
	return json.data
