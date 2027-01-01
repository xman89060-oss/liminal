class_name PassagePicker
extends RefCounted
## 決定 chunk 有沒有通道、通往哪裡、放在哪裡。

var _level: Dictionary
var _templates: Array
var _escape: EscapePlan


func _init(level: Dictionary, templates: Array, escape: EscapePlan) -> void:
	_level = level
	_templates = templates
	_escape = escape


## 決定目的地與外觀；本 chunk 沒有通道時回傳 false。
## guaranteed：本 chunk 是所屬 passage_region 中必定有通道的那一個。
func choose(plan: ChunkPlan, random: RandomNumberGenerator, guaranteed: bool) -> bool:
	plan.passage_kind = EscapePlan.KINDS[random.randi_range(0, EscapePlan.KINDS.size() - 1)]
	# 真正出口與假出口只在 0 層
	if plan.deck == 0 and _escape != null and _escape.level_id == _level["id"]:
		var gap: Vector2i = (plan.coord - _escape.chunk).abs()
		if gap == Vector2i.ZERO:
			plan.passage_to = "ESCAPE"
			plan.passage_kind = _escape.kind
			return true
		if maxi(gap.x, gap.y) == 1:
			# 真正出口周圍全是外觀不同的假出口，會把人送回起點世界。
			plan.passage_to = MapGenerator.START_LEVEL
			if plan.passage_kind == _escape.kind:
				plan.passage_kind = EscapePlan.KINDS[(EscapePlan.KINDS.find(_escape.kind) + 1) % EscapePlan.KINDS.size()]
			return true
	var near_start: bool = maxi(absi(plan.coord.x), absi(plan.coord.y)) <= 1
	var chance: bool = random.randf() < float(_level["passage_rate"]) and not near_start
	if not chance and not guaranteed:
		plan.passage_kind = ""
		return false
	var weights: PackedFloat32Array = []
	for target: Dictionary in _level["passages"]:
		weights.append(target["weight"])
	plan.passage_to = _level["passages"][MapRandom.weighted(weights, random)]["to"]
	return true


## 通道房間的模板與擺放：{"template": Dictionary, "turn": int, "pos": Vector2i}。
## 限制在 chunk 內部，不碰邊緣，因此不會擋住邊界開口，socket 也必定朝內。
## 呼叫時 plan 裡只能有連通件。
func pick(plan: ChunkPlan, random: RandomNumberGenerator) -> Dictionary:
	var template: Dictionary = _templates[random.randi_range(0, _templates.size() - 1)]
	var turn: int
	var pos: Vector2i
	if plan.rooms.is_empty():
		turn = random.randi_range(0, 3)
		var size: Vector2i = RoomPlacer.turned_size(template, turn)
		pos = Vector2i(random.randi_range(1, MapGenerator.SIZE - 1 - size.x), random.randi_range(1, MapGenerator.SIZE - 1 - size.y))
	else:
		# 只試一次可能撞上連通件，通道（包括真正出口）就消失了
		var spots: Array[Vector3i] = _free_spots(plan, template)
		var spot: Vector3i = spots[random.randi_range(0, spots.size() - 1)]
		turn = spot.z
		pos = Vector2i(spot.x, spot.y)
	return {"template": template, "turn": turn, "pos": pos}


## 所有不與連通件重疊、相鄰的位置，Vector3i(x, z, turn)。
## 不相鄰讓修復步驟一定能用 filler 把兩者都接上。
func _free_spots(plan: ChunkPlan, template: Dictionary) -> Array[Vector3i]:
	var spots: Array[Vector3i] = []
	for turn: int in 4:
		var size: Vector2i = RoomPlacer.turned_size(template, turn)
		for z: int in range(1, MapGenerator.SIZE - size.y):
			for x: int in range(1, MapGenerator.SIZE - size.x):
				var grown: Rect2i = Rect2i(Vector2i(x, z), size).grow(1)
				if not plan.rooms.any(func(room: ChunkPlan.PlacedRoom) -> bool: return grown.intersects(room.rect)):
					spots.append(Vector3i(x, z, turn))
	return spots
