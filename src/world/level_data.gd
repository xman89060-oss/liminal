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


static func escape_plan(world_seed: int) -> EscapePlan:
	var levels: Array = []
	for id: String in ids():
		levels.append(level(id))
	return EscapePlan.create(world_seed, levels)


static func _read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
