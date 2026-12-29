class_name SaveGame
extends RefCounted
## 單一存檔位置。網頁版的 user:// 由瀏覽器的 IndexedDB 保存。
## 用 Godot 的二進位格式：保留 int、Vector3 等型別（JSON 不行），且讀檔不會還原物件。

## 檔頭「LIM1」。格式改變時換掉它，舊存檔就會被視為不存在。
const MAGIC: int = 0x314D494C
const HEADER_SIZE: int = 8

## 只有測試需要改路徑，以免覆蓋玩家的存檔。
static var path: String = "user://save.dat"


static func write(data: Dictionary) -> bool:
	# 先寫暫存檔再改名，寫到一半中斷時舊存檔仍完整。
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	var payload: PackedByteArray = var_to_bytes(data)
	var stored: bool = file.store_32(MAGIC) and file.store_32(payload.size()) and file.store_buffer(payload)
	file.close()
	return stored and DirAccess.rename_absolute(temporary, path) == OK


## 沒有存檔、或檔案不完整時回傳空字典。
static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < HEADER_SIZE:
		return {}
	# 解碼前先核對檔頭與長度，避免拿壞檔去解碼而噴出引擎錯誤。
	if file.get_32() != MAGIC or file.get_32() != file.get_length() - HEADER_SIZE:
		return {}
	var data: Variant = bytes_to_var(file.get_buffer(file.get_length() - HEADER_SIZE))
	return data if data is Dictionary else {}
