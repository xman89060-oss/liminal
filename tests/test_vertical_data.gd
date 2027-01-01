extends RefCounted
## M6 資料規則：高低差、層、連通件、天空。

const DataValidator: GDScript = preload("res://tools/data_validator.gd")


func _registry() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/registry.json"))


func _level(decks: Dictionary = {}) -> Dictionary:
	var level: Dictionary = {"id": "T", "name": "t", "cell_size": 4, "height": 3.2, "theme": {}, "border_openings": [1, 2], "border_type": "open", "loop_rate": 0.2, "passages": [], "passage_region": 3, "passage_rate": 0.2, "zones": [{"id": "z", "weight": 1}]}
	if not decks.is_empty():
		level["decks"] = decks
	return level


func _decks() -> Dictionary:
	return {"min": -1, "max": 1, "pitch": 4.8, "link_region": 2, "link_rate": 0.5, "links": {"hole": 3, "ramp": 1, "stairs": 1}, "shaft_rate": 0.1, "overrides": {"-1": {"light": 0.7, "tint": "#a8a482"}}}


func _basic() -> Array:
	return [
		{"id": "T_filler", "footprint": [1, 1], "sockets": ["0,0,N", "0,0,E", "0,0,S", "0,0,W"], "tags": ["filler"]},
		{"id": "T_passage", "footprint": [1, 1], "sockets": ["0,0,S,door"], "tags": ["passage"]},
	]


func _links() -> Array:
	return [
		{"id": "T_hole", "footprint": [3, 3], "sockets": ["1,0,N"], "tags": ["link"], "link": "hole", "params": {"openings": [[1, 1, 1, 1]]}},
		{"id": "T_ramp", "footprint": [2, 5], "sockets": ["1,0,N", "1,4,S", "1,2,E", "0,0,W"], "sockets_top": ["0,4,S"], "tags": ["link"], "link": "ramp"},
		{"id": "T_stairs", "footprint": [3, 3], "sockets": ["2,2,S", "0,0,N"], "tags": ["link"], "link": "stairs"},
		{"id": "T_shaft", "footprint": [4, 4], "sockets": ["0,0,N", "3,3,S"], "tags": ["link"], "link": "shaft"},
	]


func _room(features: Array, extra: Dictionary = {}) -> Dictionary:
	var room: Dictionary = {"id": "T_room", "footprint": [6, 5], "sockets": ["0,0,N", "5,4,S"], "relief": features}
	room.merge(extra, true)
	return room


func _pit(changes: Dictionary = {}) -> Dictionary:
	var pit: Dictionary = {"type": "pit", "rect": [1, 1, 2, 2], "depth": 1.0, "ramps": ["S"], "fill": "water"}
	pit.merge(changes, true)
	return pit


func _platform(changes: Dictionary = {}) -> Dictionary:
	var platform: Dictionary = {"type": "platform", "rect": [4, 1, 1, 2], "height": 0.9, "ramps": ["S"], "steps": true}
	platform.merge(changes, true)
	return platform


func _run(level: Dictionary, rooms: Array) -> String:
	return "\n".join(DataValidator.new().validate(_registry(), {"T": level}, {"T": _basic() + rooms}))


func _relief(features: Array, extra: Dictionary = {}, level: Dictionary = {}) -> String:
	return _run(_level() if level.is_empty() else level, [_room(features, extra)])


func _linked(decks: Dictionary, rooms: Array = _links()) -> String:
	return _run(_level(decks), rooms)


## cases：[實際輸出, 預期包含的文字]
func _expect_all(cases: Array) -> String:
	for i: int in cases.size():
		if not (cases[i][0] as String).contains(cases[i][1]):
			return "第 %d 項預期「%s」，實際「%s」" % [i, cases[i][1], cases[i][0]]
	return ""


func test_valid_relief_passes() -> String:
	var out: String = _relief([_pit(), _platform()], {"layout": "pillars", "params": {"width": 0.16}})
	return out


func test_relief_size_limits() -> String:
	return _expect_all([
		[_relief([_pit({"depth": 1.5, "run": 6.0, "rect": [1, 1, 2, 3]})]), "下沉深度"],
		[_relief([_pit({"depth": 1.2})], {}, _level(_decks())), "不可超過 1.0"],
		[_relief([_platform({"height": 1.3})]), "高台不可超過"],
		[_relief([_platform({"height": 1.2})], {"height_scale": 0.9}), "淨高"],
		[_relief([_pit({"run": 2.0})]), "run 要"],
		[_relief([_pit({"rect": [1, 1, 2, 0.5]})]), "坡道比下沉區長"],
		[_relief([_pit({"depth": 0.1})]), "液面"],
	])


func test_relief_placement_rules() -> String:
	return _expect_all([
		[_relief([_pit({"rect": [0.1, 1, 2, 2]})]), "離房間邊界"],
		[_relief([_platform({"rect": [4, 1, 1, 3.5]})]), "離房間邊界"],
		[_relief([_pit(), _platform({"rect": [2, 1, 1, 2]})]), "重疊"],
		[_relief([_pit({"ramps": ["S", "E"]})]), "相鄰邊"],
		[_relief([_pit({"ramps": []})]), "至少要有一邊"],
		[_relief([_pit({"hieght": 1})]), "未知欄位 hieght"],
		[_relief([_pit()], {"water": 0.2}), "不可有 relief"],
		[_relief([_pit()], {"params": {"fixture": "slide"}}), "不可有 relief"],
		[_relief([_pit()], {"layout": "stubs"}), "empty 或 pillars"],
	])


## 高台的坡道落在下沉區邊上：從地面上不了坡道，台面就走不到。
func test_unreachable_area_is_rejected() -> String:
	var platform: Dictionary = {"type": "platform", "rect": [1, 1, 2, 1], "height": 0.9, "ramps": ["S"]}
	var pit: Dictionary = {"type": "pit", "rect": [1, 2.5625, 2, 1], "depth": 0.5, "ramps": ["S"]}
	return _expect_all([[_relief([platform, pit]), "走不到"]])


## 柱子擋住整條窄坡道時，池底回不來。
func test_pillar_blocking_ramp_is_rejected() -> String:
	var pit: Dictionary = {"type": "pit", "rect": [1.85, 1.2, 0.3, 2], "depth": 1.0, "ramps": ["N"]}
	var extra: Dictionary = {"layout": "pillars", "params": {"width": 0.4}}
	return _expect_all([[_relief([pit], extra), "走不到"]])


## 落差邊對較低的一側是牆：柱子和坑壁之間要塞得下玩家（直徑 0.6 m）。
func test_gap_between_pillar_and_pit_wall_must_fit_player() -> String:
	var narrow: Dictionary = {"type": "pit", "rect": [1.8125, 0.8, 0.375, 2], "depth": 1.0, "ramps": ["N"]}
	var wide: Dictionary = {"type": "pit", "rect": [1.625, 0.8, 0.75, 2], "depth": 1.0, "ramps": ["N"]}
	var extra: Dictionary = {"layout": "pillars", "params": {"width": 0.16}}
	var out: String = _relief([wide], extra)
	return out if not out.is_empty() else _expect_all([[_relief([narrow], extra), "走不到"]])


func test_ramp_top_needs_room_to_step_off() -> String:
	var platform: Dictionary = {"type": "platform", "rect": [1, 3.25, 2, 1], "height": 0.9, "ramps": ["W"]}
	var out: String = _relief([_pit(), platform])
	if not out.is_empty():
		return out
	var cases: Array = []
	for z: float in [3.0125, 3.05]:
		var close: Dictionary = platform.duplicate()
		close["rect"] = [1, z, 2, 1]
		cases.append([_relief([_pit(), close]), "走不到"])
	return _expect_all(cases)


func test_valid_decks_and_links_pass() -> String:
	return _linked(_decks())


func test_single_deck_shaft_world_passes() -> String:
	return _run(_level({"min": 0, "max": 0, "pitch": 4.8, "shaft_rate": 0.2}), [_links()[3]])


func test_deck_rules() -> String:
	var no_two_way: Dictionary = _decks()
	no_two_way["links"] = {"hole": 1}
	var low_pitch: Dictionary = _decks()
	low_pitch["pitch"] = 4.0
	var bad_range: Dictionary = _decks()
	bad_range["min"] = 1
	var bad_override: Dictionary = _decks()
	bad_override["overrides"] = {"5": {"tint": "red"}}
	var infinite: Dictionary = _decks()
	infinite["min"] = null
	infinite["max"] = null
	infinite.erase("overrides")
	var tall: Dictionary = {"id": "T_tall", "footprint": [3, 3], "sockets": ["0,0,N"], "height_scale": 2}
	return _expect_all([
		[_linked(no_two_way), "雙向種類"],
		[_linked(low_pitch), "pitch 至少"],
		[_linked(bad_range), "包含 0 層"],
		[_linked(bad_override), "不在範圍內"],
		[_linked(bad_override), "tint"],
		[_linked(_decks(), _links().slice(0, 3)), "用到 shaft"],
		[_linked(infinite, _links() + [tall]), "永遠不會出現"],
	])


func test_link_room_rules() -> String:
	var short_ramp: Dictionary = _links()[1].duplicate()
	short_ramp["footprint"] = [2, 4]
	short_ramp["sockets"] = ["1,0,N"]
	short_ramp["sockets_top"] = ["1,0,N"]
	var blocked: Dictionary = _links()[1].duplicate()
	blocked["sockets_top"] = ["0,2,W"]
	var stairs: Dictionary = _links()[2].duplicate()
	stairs["sockets"] = ["0,2,S"]
	var small_hole: Dictionary = _links()[0].duplicate()
	small_hole["params"] = {"openings": [[1, 1, 0.2, 1]]}
	var edge_hole: Dictionary = _links()[0].duplicate()
	edge_hole["params"] = {"openings": [[0.1, 1, 1, 1]]}
	var untagged: Dictionary = _links()[3].duplicate()
	untagged["tags"] = []
	return _expect_all([
		[_linked(_decks(), [short_ramp]), "坡道太短"],
		[_linked(_decks(), [blocked]), "坡體或梯段"],
		[_linked(_decks(), [stairs]), "坡體或梯段"],
		[_linked(_decks(), [small_hole]), "短邊"],
		[_linked(_decks(), [edge_hole]), "離房間邊界"],
		[_linked(_decks(), [untagged]), "要一起出現"],
		[_linked({}, [_links()[0]]), "沒有 decks"],
	])


func test_sky_must_be_a_color() -> String:
	var level: Dictionary = _level()
	level["theme"] = {"sky": "night"}
	var fine: Dictionary = _level()
	fine["theme"] = {"sky": "#0b0f1e"}
	var out: String = _run(fine, [])
	return out if not out.is_empty() else _expect_all([[_run(level, []), "theme.sky"]])
