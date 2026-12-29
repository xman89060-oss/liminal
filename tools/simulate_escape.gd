extends SceneTree
## 模擬找到出口要多久、沒有線索碰巧遇到的機率。模型與假設見 escape_sim.gd。
## godot --headless --no-header -s tools/simulate_escape.gd -- [局數] [起始種子] [亂走段數] [放棄門檻]
## 一局約數秒到數十秒；可用不同起始種子同時跑多個行程，再看各自結果。

const Sim: GDScript = preload("res://tools/escape_sim.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var trials: int = args[0].to_int() if args.size() > 0 else 10
	var first: int = args[1].to_int() if args.size() > 1 else 1
	var segments: int = args[2].to_int() if args.size() > 2 else 1000
	var give_up: int = args[3].to_int() if args.size() > 3 else Sim.GIVE_UP_CHUNKS
	for careful: bool in [true, false]:
		if trials <= 0:
			break
		var results: Array[Dictionary] = []
		for i: int in trials:
			var result: Dictionary = Sim.play(first + i, careful, give_up)
			results.append(result)
			# 逐局輸出原始數字，方便合併多個行程的結果
			print("RAW %s seed=%d done=%d hours=%.2f clue_hours=%.2f travel_hours=%.2f final_hours=%.2f passages=%d" % [
				"careful" if careful else "casual", first + i, int(result["done"]), result["seconds"] / 3600.0,
				result["clue_seconds"] / 3600.0, result["travel"] / 3600.0, result["final"] / 3600.0, result["passages"]])
		_report("熟練玩家" if careful else "一般玩家", results)
	if segments > 0:
		_report_clueless(first, segments)
	quit()


func _report_clueless(world_seed: int, segments: int) -> void:
	var stats: Dictionary = Sim.wander(world_seed, segments)
	var count: float = stats["segments"]
	var crossings: float = stats["crossings"] / count
	var hours: float = stats["seconds"] / 3600.0
	var per_segment: float = Sim.hit_bound(crossings)
	# 出口在三個候選世界之一
	var per_hour: float = stats["in_escape_worlds"] / hours * per_segment / 3.0
	print("\n== 沒有線索、看到通道就進去（%d 段，%.0f 小時）" % [stats["segments"], hours])
	print("每段跨 %.1f 次 chunk 邊界、%.0f 分鐘，離抵達點最遠 %d 個 chunk；實際碰到出口 %d 次" % [
		crossings, hours * 60.0 / count, stats["farthest"], stats["exits"]])
	print("每段踏進出口 chunk 的機率上限 %s；玩 100 小時碰到的機率上限 %.4f%%" % [
		String.num_scientific(per_segment), (1.0 - exp(-per_hour * 100.0)) * 100.0])

	var per_chunk: float = 0.0
	for id: String in ["L3", "L6", "L7"]:
		per_chunk += Sim.sweep_seconds(world_seed, id, 3) / 3.0
	var side: int = (EscapePlan.MAX_DISTANCE - EscapePlan.MIN_DISTANCE + 1) * 2
	var expected: float = 3.0 * side * side / 2.0
	print("\n== 沒有線索、地毯式找遍三個候選世界（熟練玩家）")
	print("整個看完一個 chunk 要 %.1f 分鐘，平均要看 %.0f 個，約 %.0f 小時（未計假出口把人送回起點）" % [
		per_chunk / 60.0, expected, expected * per_chunk / 3600.0])


func _report(title: String, results: Array[Dictionary]) -> void:
	var finished: Array[Dictionary] = results.filter(func(r: Dictionary) -> bool: return r["done"])
	print("\n== 有線索：%s（步行，%d/%d 局走到出口）" % [title, finished.size(), results.size()])
	if finished.is_empty():
		return
	for row: Array in [["總時間", "seconds"], ["　找齊線索", "clue_seconds"], ["　前往出口世界", "travel"], ["　依門牌走到出口", "final"]]:
		var values: Array = finished.map(func(r: Dictionary) -> float: return r.get(row[1], 0.0) / 3600.0)
		values.sort()
		print("%s：中位數 %.1f 小時（快的一成 %.1f，慢的一成 %.1f）" % [
			row[0], values[values.size() / 2], values[values.size() / 10], values[values.size() * 9 / 10]])
