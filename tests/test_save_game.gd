extends RefCounted

const TEST_PATH: String = "user://test_save.dat"


## 換到測試路徑執行，結束後清掉並還原，不碰玩家的存檔。
func _with_test_file(body: Callable) -> String:
	var original: String = SaveGame.path
	SaveGame.path = TEST_PATH
	DirAccess.remove_absolute(TEST_PATH)
	var result: String = body.call()
	DirAccess.remove_absolute(TEST_PATH)
	SaveGame.path = original
	return result


func test_no_save_reads_empty() -> String:
	return _with_test_file(func() -> String:
		return "" if SaveGame.read().is_empty() else "沒有存檔時應為空")


func test_round_trip_keeps_types_and_overwrites() -> String:
	return _with_test_file(func() -> String:
		var state: WorldState = WorldState.new()
		state.set_value("L0/-2/5/door", true)
		if not SaveGame.write({"world_seed": 1}):
			return "第一次寫入失敗"
		var data: Dictionary = {"world_seed": 9223372036854775807, "level": "L0", "position": Vector3(1.5, 0.0, -20.25), "state": state.to_dict()}
		if not SaveGame.write(data):
			return "覆寫失敗"
		var loaded: Dictionary = SaveGame.read()
		if loaded != data:
			return "讀回內容不符：%s" % str(loaded)
		if typeof(loaded["world_seed"]) != TYPE_INT or typeof(loaded["position"]) != TYPE_VECTOR3:
			return "型別沒有保留"
		return "")


func test_broken_save_reads_empty() -> String:
	return _with_test_file(func() -> String:
		SaveGame.write({"world_seed": 5})
		var whole: PackedByteArray = FileAccess.get_file_as_bytes(TEST_PATH)
		for bytes: PackedByteArray in [PackedByteArray(), "not a save file".to_utf8_buffer(), whole.slice(0, whole.size() - 3)]:
			var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
			file.store_buffer(bytes)
			file.close()
			if not SaveGame.read().is_empty():
				return "壞掉的存檔（%d bytes）應視為沒有存檔" % bytes.size()
		return "")
