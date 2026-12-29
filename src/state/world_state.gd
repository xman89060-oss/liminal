class_name WorldState
extends RefCounted
## 世界狀態：只存「與初始生成的差異」。開門、拾取等改變一律經過這裡。
## key 格式為「L0/x/z/名稱」；值只能是純資料（不可放 Object），才能存檔與傳輸。

## 只在值確實改變時發出；差異被移除時 value 為 null。
signal changed(key: String, value: Variant)

var _values: Dictionary = {}


## 設為 null 代表回到初始生成的狀態，因此直接移除差異。
func set_value(key: String, value: Variant) -> void:
	if value == null:
		if _values.erase(key):
			changed.emit(key, null)
		return
	# 型別要先比較：不同型別用 == 比較會在執行時出錯。
	var old: Variant = _values.get(key)
	if typeof(old) == typeof(value) and old == value:
		return
	_values[key] = _copy(value)
	changed.emit(key, _copy(value))


func get_value(key: String, fallback: Variant = null) -> Variant:
	return _copy(_values[key]) if _values.has(key) else fallback


func to_dict() -> Dictionary:
	return _values.duplicate(true)


## 整份取代。逐筆經由 set_value，讓已訂閱的畫面只收到實際的變化。
func from_dict(data: Dictionary) -> void:
	for key: String in _values.keys():
		if not data.has(key):
			set_value(key, null)
	for key: String in data:
		set_value(key, data[key])


## 容器是參照型別；不複製的話，外部修改會繞過 set_value 與 changed。
static func _copy(value: Variant) -> Variant:
	if value is Array or value is Dictionary:
		return value.duplicate(true)
	if typeof(value) >= TYPE_PACKED_BYTE_ARRAY:
		return value.duplicate()
	return value
