extends RefCounted
## 布簾隔間與附輪屏風。房間模板以 params.curtains 指定沿用 RoomLayout 的哪一種配置：
## "partitions" 掛整幅布簾、"stubs" 擺屏風。模板的 layout 要是 empty，RoomBuilder 才不會另外蓋牆。
## 位置與隔間牆完全相同，通路的保證沿用 RoomLayout。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")

## 布簾：下擺離地、上緣掛在吊軌下。下面看得到對面的地板，上面看得到對面的天花板。
const HEM: float = 0.32
const CURTAIN_TOP: float = 2.1
const RAIL: float = 2.15
const CURTAIN_DEPTH: float = 0.12
const HOOK_STEP: float = 0.3

const SCREEN_TOP: float = 1.85
const SCREEN_DEPTH: float = 0.16
## 屏風每扇大約的寬度與左右折出的距離
const PANEL: float = 0.6
const FOLD: float = 0.055


static func build(batch: PropBatch, room: ChunkPlan.PlacedRoom, level: Dictionary) -> void:
	var style: String = room.template.get("params", {}).get("curtains", "")
	if style.is_empty():
		return
	var ceiling: float = WallBoxes.room_height(room, level)
	for line: PackedVector2Array in lines(room, level["cell_size"]):
		var middle: Vector2 = (line[0] + line[1]) * 0.5
		var length: float = line[0].distance_to(line[1])
		var turned: bool = absf(line[1].y - line[0].y) > absf(line[1].x - line[0].x)
		batch.place(Vector3(middle.x, 0, middle.y), 1 if turned else 0)
		if style == "stubs":
			_screen(batch, length)
		else:
			_curtain(batch, length, ceiling)


## 每道隔間的兩端（chunk 座標，公尺）。碰到房間外牆的一端縮到牆面之外。
static func lines(room: ChunkPlan.PlacedRoom, cell: float) -> Array[PackedVector2Array]:
	var probe: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	probe.template = room.template.merged({"layout": room.template.get("params", {}).get("curtains", "")}, true)
	probe.rect = room.rect
	probe.seed = room.seed
	var trim: float = RoomLayout.WALL * cell / 2.0 + 0.03
	var inside: Rect2 = Rect2(Vector2(room.rect.position) * cell, Vector2(room.rect.size) * cell).grow(-trim)
	var out: Array[PackedVector2Array] = []
	for rect: Rect2 in RoomLayout.build(probe):
		var center: Vector2 = rect.get_center()
		var from: Vector2 = Vector2(rect.position.x, center.y)
		var to: Vector2 = Vector2(rect.end.x, center.y)
		if rect.size.y > rect.size.x:
			from = Vector2(center.x, rect.position.y)
			to = Vector2(center.x, rect.end.y)
		out.append(PackedVector2Array([(from * cell).clamp(inside.position, inside.end), (to * cell).clamp(inside.position, inside.end)]))
	return out


## 目前擺放點在隔間中央、區域 X 軸沿著隔間。
static func _curtain(batch: PropBatch, length: float, ceiling: float) -> void:
	var height: float = CURTAIN_TOP - HEM
	var middle: float = (CURTAIN_TOP + HEM) * 0.5
	var half: float = length * 0.5
	batch.solid(Vector3(0, RAIL * 0.5, 0), Vector3(length, RAIL, CURTAIN_DEPTH))
	if not batch.fine:
		batch.box(Vector3(0, RAIL, 0), Vector3(length, 0.035, 0.035), "trim")
		for side: int in [-1, 1]:
			batch.plate(Vector3(0, middle, side * 0.01), Vector2(length - 0.04, height), side, "prop")
		return
	batch.pipe(Vector3(-half, RAIL, 0), Vector3(half, RAIL, 0), 0.018, 6, "trim")
	for x: float in [-1.0, 1.0]:
		var at: float = x * (half - 0.03)
		batch.pipe(Vector3(at, RAIL, 0), Vector3(at, ceiling, 0), 0.011, 5, "trim")
	for turn: int in [0, 2]:
		batch.push(Vector3.ZERO, turn)
		batch.pleats(Vector3(0, middle, 0), Vector2(length - 0.04, height))
		batch.pop()
	var hooks: int = floori((length - 0.1) / HOOK_STEP) + 1
	for i: int in hooks:
		var x: float = (i - (hooks - 1) * 0.5) * HOOK_STEP
		for side: int in [-1, 1]:
			batch.plate(Vector3(x, (CURTAIN_TOP + RAIL) * 0.5, side * 0.004), Vector2(0.014, RAIL - CURTAIN_TOP + 0.02), side)


## 幾扇鐵管框接成的屏風，折成鋸齒狀站在輪子上。
static func _screen(batch: PropBatch, length: float) -> void:
	batch.solid(Vector3(0, SCREEN_TOP * 0.5, 0), Vector3(length, SCREEN_TOP, SCREEN_DEPTH))
	var count: int = clampi(roundi(length / PANEL), 2, 4)
	var sides: int = 6 if batch.fine else 3
	var joints: Array[Vector3] = []
	for i: int in count + 1:
		joints.append(Vector3(length * (float(i) / count - 0.5), 0, FOLD if i % 2 == 1 else -FOLD))
	for joint: Vector3 in joints:
		batch.pipe(joint + Vector3(0, 0.04, 0), joint + Vector3(0, SCREEN_TOP, 0), 0.016, sides, "trim")
		batch.box(joint + Vector3(0, 0.025, 0), Vector3(0.045, 0.05, 0.045), "trim")
	for i: int in count:
		for y: float in [0.24, SCREEN_TOP - 0.03]:
			batch.pipe(joints[i] + Vector3(0, y, 0), joints[i + 1] + Vector3(0, y, 0), 0.012, sides, "trim")
		var low: Vector3 = Vector3(0, 0.28, 0)
		batch.folded_panel(joints[i] + low, joints[i + 1] + low, SCREEN_TOP - 0.36)
