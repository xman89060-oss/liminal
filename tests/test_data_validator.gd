extends RefCounted

const DataValidator: GDScript = preload("res://tools/data_validator.gd")
const REGISTRY: Dictionary = {"socket_types": ["open", "wide", "door"], "layouts": ["empty"], "tags": ["filler", "passage"]}


func _level() -> Dictionary:
	return {"id": "T", "name": "t", "cell_size": 4, "height": 3, "theme": {}, "border_openings": [1, 2], "border_type": "open", "loop_rate": 0.2, "passages": [], "passage_region": 3, "passage_rate": 0.2, "zones": [{"id": "z", "weight": 1}]}


func _filler() -> Dictionary:
	return {"id": "T_filler", "footprint": [1, 1], "sockets": ["0,0,N", "0,0,E", "0,0,S", "0,0,W"], "tags": ["filler"]}


func _passage() -> Dictionary:
	return {"id": "T_passage", "footprint": [1, 1], "sockets": ["0,0,S,door"], "tags": ["passage"]}


func _run(level: Dictionary, rooms: Array) -> String:
	return "\n".join(DataValidator.new().validate(REGISTRY, {"T": level}, {"T": rooms}))


func _expect(output: String, text: String) -> String:
	return "" if output.contains(text) else "預期包含「%s」，實際為「%s」" % [text, output]


func test_valid_data_passes() -> String:
	return _run(_level(), [_filler(), _passage()])


func test_socket_must_be_on_edge() -> String:
	var room: Dictionary = {"id": "T_bad", "footprint": [3, 3], "sockets": ["1,1,N"]}
	return _expect(_run(_level(), [_filler(), room]), "不在外緣")


func test_duplicate_id_is_rejected() -> String:
	return _expect(_run(_level(), [_filler(), _filler()]), "id 重複")


func test_unknown_key_is_rejected() -> String:
	var room: Dictionary = _filler()
	room["wieght"] = 3
	return _expect(_run(_level(), [room]), "未知欄位 wieght")


func test_filler_is_required() -> String:
	return _expect(_run(_level(), []), "filler")


func test_passage_target_must_exist() -> String:
	var level: Dictionary = _level()
	level["passages"] = [{"to": "L99", "weight": 1}]
	return _expect(_run(level, [_filler()]), "不存在的樓層 L99")


func test_zone_tag_must_exist() -> String:
	var level: Dictionary = _level()
	level["zones"] = [{"id": "z", "weight": 1, "bias": {"opne": 2}}]
	return _expect(_run(level, [_filler()]), "未知 tag opne")


func test_world_without_return_is_rejected() -> String:
	var start: Dictionary = _level()
	start["id"] = "L0"
	start["passages"] = [{"to": "L1", "weight": 1}]
	var trap: Dictionary = _level()
	trap["id"] = "L1"
	var rooms: Dictionary = {}
	for id: String in ["L0", "L1"]:
		var filler: Dictionary = _filler()
		var passage: Dictionary = _passage()
		filler["id"] = id + "_filler"
		passage["id"] = id + "_passage"
		rooms[id] = [filler, passage]
	return _expect("\n".join(DataValidator.new().validate(REGISTRY, {"L0": start, "L1": trap}, rooms)), "回不到 L0")
