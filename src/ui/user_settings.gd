class_name UserSettings
extends RefCounted
## 玩家偏好（不屬於世界狀態，所以不放在存檔裡）。

const PATH: String = "user://settings.cfg"
const SECTION: String = "settings"
const MIN_SENSITIVITY: float = 0.2
const MAX_SENSITIVITY: float = 3.0

static var _shared: UserSettings

var volume: float = 0.8:
	set(value):
		volume = clampf(value, 0.0, 1.0)

## 視角靈敏度倍率；由整合端套用到玩家。
var look_sensitivity: float = 1.0:
	set(value):
		look_sensitivity = clampf(value, MIN_SENSITIVITY, MAX_SENSITIVITY)


static func shared() -> UserSettings:
	if _shared == null:
		_shared = load_from(PATH)
	return _shared


static func load_from(path: String) -> UserSettings:
	var result: UserSettings = UserSettings.new()
	var file: ConfigFile = ConfigFile.new()
	if FileAccess.file_exists(path) and file.load(path) == OK:
		result.volume = float(file.get_value(SECTION, "volume", result.volume))
		result.look_sensitivity = float(file.get_value(SECTION, "look_sensitivity", result.look_sensitivity))
	return result


func save_to(path: String) -> bool:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(SECTION, "volume", volume)
	file.set_value(SECTION, "look_sensitivity", look_sensitivity)
	return file.save(path) == OK


func apply_volume() -> void:
	AudioServer.set_bus_mute(0, volume <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))
