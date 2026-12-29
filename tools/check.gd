extends SceneTree
## 一次檢查語法、資料與測試。成功只印一行，失敗只印錯誤，以節省 token。

const DataValidator: GDScript = preload("res://tools/data_validator.gd")
const MAX_ERRORS: int = 20


## 攔截引擎錯誤：測試中途出錯時，回傳值仍是空字串，只看回傳值會誤判為通過。
class ErrorCounter extends Logger:
	var count: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			count += 1


var errors: Array[String] = []
var error_counter: ErrorCounter = ErrorCounter.new()


func _initialize() -> void:
	OS.add_logger(error_counter)
	var scripts: Array[String] = []
	for root: String in ["res://src", "res://tests", "res://tools"]:
		_collect(root, scripts)
	var tests: int = 0
	for path: String in scripts:
		if path == "res://tools/check.gd":
			continue
		var script: GDScript = load(path) as GDScript
		if script == null or not script.can_instantiate():
			errors.append("%s: 無法編譯" % path)
		elif path.get_file().begins_with("test_"):
			tests += _run_tests(script, path)
	var validator: RefCounted = DataValidator.new()
	errors.append_array(validator.validate_dir("res://data"))
	for i: int in mini(errors.size(), MAX_ERRORS):
		print("FAIL ", errors[i])
	if errors.size() > MAX_ERRORS:
		print("……另有 %d 個錯誤" % (errors.size() - MAX_ERRORS))
	if errors.is_empty():
		print("OK scripts=%d rooms=%d tests=%d" % [scripts.size(), validator.room_count, tests])
	quit(0 if errors.is_empty() else 1)


func _collect(dir: String, out: Array[String]) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() == "gd":
			out.append(dir + "/" + file)
	for sub: String in DirAccess.get_directories_at(dir):
		_collect(dir + "/" + sub, out)


func _run_tests(script: GDScript, path: String) -> int:
	var count: int = 0
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		if not method_name.begins_with("test_"):
			continue
		count += 1
		var errors_before: int = error_counter.count
		var result: Variant = script.new().call(method_name)
		if error_counter.count > errors_before or not result is String:
			errors.append("%s %s: 執行中出錯或沒有回傳 String" % [path.get_file(), method_name])
		elif not result.is_empty():
			errors.append("%s %s: %s" % [path.get_file(), method_name, result])
	return count
