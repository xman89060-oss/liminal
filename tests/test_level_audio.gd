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


func test_event_settings_are_valid() -> String:
	for id: String in LevelData.ids():
		var theme: Dictionary = LevelData.level(id)["theme"]
		var reverb: float = float(theme.get("reverb", 0.0))
		if reverb < 0.0 or reverb > 1.0:
			return "%s 的 reverb 應介於 0～1" % id
		var events: Array = theme.get("events", [])
		if events.size() > AmbientAudio.MAX_EVENTS:
			return "%s 的 events 太多" % id
		for spec: Dictionary in events:
			if spec.get("sound") not in EventSynth.NAMES:
				return "%s 的 sound 不認得" % id
			if float(spec.get("db", 1.0)) > 0.0:
				return "%s 的 events.db 應不大於 0" % id
			var gap: Array = spec.get("gap", [])
			if gap.size() != 2 or float(gap[0]) <= 0.0 or float(gap[1]) < float(gap[0]):
				return "%s 的 gap 應為 [最短, 最長]" % id
	return ""


func test_worlds_have_the_sounds_in_maps_doc() -> String:
	var expected: Dictionary = {"L1": "drip", "L2": "knock", "L3": "drip", "L6": "bell", "L7": "beep"}
	for id: String in expected:
		var sounds: Array = LevelData.level(id)["theme"].get("events", []).map(func(spec: Dictionary) -> String: return spec["sound"])
		if expected[id] not in sounds:
			return "%s 沒有 %s" % [id, expected[id]]
	if not LevelData.level("L3")["theme"].has("water_db"):
		return "L3 沒有水聲"
	return ""
