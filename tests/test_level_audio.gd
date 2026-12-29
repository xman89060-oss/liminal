extends RefCounted
## 各世界的環境聲參數（data/levels 的 theme）。

const KEYS: Array[String] = ["hum_db", "hum_hz", "air_db", "step_db", "step_hardness"]


func test_every_level_sets_its_own_audio() -> String:
	var seen: Dictionary = {}
	for id: String in LevelData.ids():
		var theme: Dictionary = LevelData.level(id)["theme"]
		var values: Array = []
		for key: String in KEYS:
			if not theme.has(key):
				return "%s 缺少 %s" % [id, key]
			values.append(float(theme[key]))
		if str(values) in seen:
			return "%s 與 %s 的聲音參數相同" % [id, seen[str(values)]]
		seen[str(values)] = id
	return ""


func test_audio_values_are_in_range() -> String:
	for id: String in LevelData.ids():
		var theme: Dictionary = LevelData.level(id)["theme"]
		for key: String in ["hum_db", "air_db", "step_db"]:
			if float(theme[key]) > 0.0 or float(theme[key]) < -60.0:
				return "%s 的 %s 應介於 -60～0" % [id, key]
		# 嗡鳴含 7 倍泛音，超過取樣率一半會變成雜音。
		var hum_hz: float = float(theme["hum_hz"])
		if hum_hz <= 0.0 or hum_hz * 7.0 >= SoundSynth.LOOP_RATE / 2.0:
			return "%s 的 hum_hz 超出範圍" % id
		if float(theme["step_hardness"]) < 0.0 or float(theme["step_hardness"]) > 1.0:
			return "%s 的 step_hardness 應介於 0～1" % id
	return ""
