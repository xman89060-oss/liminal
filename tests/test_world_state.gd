extends RefCounted


func _record(state: WorldState) -> Array:
	var events: Array = []
	state.changed.connect(func(key: String, value: Variant) -> void: events.append([key, value]))
	return events


func test_set_get_and_fallback() -> String:
	var state: WorldState = WorldState.new()
	if state.get_value("L0/0/0/door") != null or state.get_value("L0/0/0/door", false) != false:
		return "沒有差異時應回傳 fallback"
	state.set_value("L0/0/0/door", true)
	if state.get_value("L0/0/0/door", false) != true:
		return "讀不到寫入的值"
	return ""


func test_changed_only_on_real_change() -> String:
	var state: WorldState = WorldState.new()
	var events: Array = _record(state)
	state.set_value("L0/1/2/item", 1)
	state.set_value("L0/1/2/item", 1)
	state.set_value("L0/1/2/item", "taken")
	state.set_value("L0/1/2/item", null)
	state.set_value("L0/1/2/item", null)
	var expected: Array = [["L0/1/2/item", 1], ["L0/1/2/item", "taken"], ["L0/1/2/item", null]]
	if events != expected:
		return "事件不符：%s" % str(events)
	if not state.to_dict().is_empty():
		return "設為 null 後不應留下差異"
	return ""


func test_containers_cannot_be_changed_from_outside() -> String:
	var state: WorldState = WorldState.new()
	var source: Dictionary = {"items": ["a"]}
	state.set_value("L0/0/0/box", source)
	source["items"].append("b")
	state.get_value("L0/0/0/box")["items"].append("c")
	state.to_dict()["L0/0/0/box"]["items"].append("d")
	var bytes: PackedByteArray = [1]
	state.set_value("L0/0/0/bytes", bytes)
	bytes.append(2)
	if state.get_value("L0/0/0/box") != {"items": ["a"]}:
		return "字典被外部改到：%s" % str(state.get_value("L0/0/0/box"))
	if state.get_value("L0/0/0/bytes") != PackedByteArray([1]):
		return "packed array 被外部改到"
	return ""


func test_from_dict_replaces_and_reports_differences() -> String:
	var state: WorldState = WorldState.new()
	state.set_value("L0/0/0/same", 1)
	state.set_value("L0/0/0/gone", 2)
	var events: Array = _record(state)
	state.from_dict({"L0/0/0/same": 1, "L1/3/-4/new": 3})
	if events != [["L0/0/0/gone", null], ["L1/3/-4/new", 3]]:
		return "事件不符：%s" % str(events)
	if state.to_dict() != {"L0/0/0/same": 1, "L1/3/-4/new": 3}:
		return "內容不符：%s" % str(state.to_dict())
	return ""
