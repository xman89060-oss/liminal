class_name LevelData
extends RefCounted
## 讀取 data/ 的樓層與房間。


static func ids() -> Array[String]:
	var result: Array[String] = []
	for file: String in DirAccess.get_files_at("res://data/levels"):
		if file.get_extension() == "json":
			result.append(file.get_basename())
	result.sort()
	return result


static func level(id: String) -> Dictionary:
	return _read("res://data/levels/%s.json" % id)


static func rooms(id: String) -> Array:
	return _read("res://data/rooms/%s.json" % id)


static func generator(world_seed: int, id: String) -> MapGenerator:
	return MapGenerator.new(world_seed, level(id), rooms(id), escape_plan(world_seed))


## 世界高度 y（腳底）在哪一層。下沉區最深 1.0 m，往上偏 1.1 仍算本層；沒有 decks 時為 0。
static func deck_at(y: float, level: Dictionary) -> int:
	var decks: Dictionary = level.get("decks", {})
	if decks.is_empty():
		return 0
	var deck: int = floori((y + 1.1) / float(decks["pitch"]))
	if decks["min"] != null:
		deck = maxi(deck, int(decks["min"]))
	if decks["max"] != null:
		deck = mini(deck, int(decks["max"]))
	return deck


## 該層地板的世界高度。
static func deck_y(deck: int, level: Dictionary) -> float:
	var decks: Dictionary = level.get("decks", {})
	return 0.0 if decks.is_empty() else deck * float(decks["pitch"])


static func escape_plan(world_seed: int) -> EscapePlan:
	var levels: Array = []
	for id: String in ids():
		levels.append(level(id))
	return EscapePlan.create(world_seed, levels)


static func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
