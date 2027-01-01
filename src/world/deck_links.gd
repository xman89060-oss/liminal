class_name DeckLinks
extends RefCounted
## 層與層之間的連通件放在哪裡（docs/vertical.md「層與連通件」）。
## 只由樓板或深井的雜湊決定，所以上下兩層各自生成、不論先後都得到同一個結果。
## 傳回的擺放是 {"template": Dictionary, "turn": int, "rect": Rect2i, "seed": int}，沒有時為空字典。

## 偶數樓板放西半、奇數樓板放東半（cell 欄，含頭尾），同一層上下兩個連通件才不會重疊或相鄰。
const EVEN_COLUMNS: Vector2i = Vector2i(1, 7)
const ODD_COLUMNS: Vector2i = Vector2i(9, 14)
const SHAFT_COLUMNS: Vector2i = Vector2i(1, MapGenerator.SIZE - 2)
## 順序固定，抽種類時不受資料裡的欄位順序影響
const KINDS: Array[String] = ["hole", "ramp", "stairs"]
const TWO_WAY: Array[String] = ["ramp", "stairs"]
## 非最高層的房間高度 ≤ pitch − DECK_GAP
const DECK_GAP: float = 1.2
const EPSILON: float = 0.001

var _world_seed: int
var _level: Dictionary
var _decks: Dictionary
## 種類 -> 該種類的房間模板
var _templates: Dictionary = {}


func _init(world_seed: int, level: Dictionary, rooms: Array) -> void:
	_world_seed = world_seed
	_level = level
	_decks = level.get("decks", {})
	for room: Dictionary in rooms:
		if room.has("link"):
			_templates.get_or_add(room["link"], []).append(room)


## 有兩層以上。
func is_multi() -> bool:
	return not _decks.is_empty() and (_decks["min"] == null or _decks["max"] == null or _decks["min"] != _decks["max"])


## 樓板 slab 夾在 slab 層與 slab + 1 層之間。
func has_slab(slab: int) -> bool:
	if _decks.is_empty():
		return false
	return (_decks["min"] == null or slab >= int(_decks["min"])) and (_decks["max"] == null or slab < int(_decks["max"]))


## 房間高度能不能放在這一層：挑高房只出現在最高層。
func fits(room: Dictionary, deck: int) -> bool:
	if _decks.is_empty() or (_decks["max"] != null and deck >= int(_decks["max"])):
		return true
	return float(_level["height"]) * float(room.get("height_scale", 1.0)) <= float(_decks["pitch"]) - DECK_GAP + EPSILON


## 所屬 link_region 中，每一片樓板都有雙向連通件的 chunk。
## 不排除起點周圍：小區域（例如 2×2）可能整個落在起點旁。
func link_chunk_for(coord: Vector2i) -> Vector2i:
	var size: int = int(_decks.get("link_region", 1))
	var region: Vector2i = Vector2i(floori(float(coord.x) / size), floori(float(coord.y) / size))
	var random: RandomNumberGenerator = _rng(["link_region", region.x, region.y])
	return region * size + Vector2i(random.randi_range(0, size - 1), random.randi_range(0, size - 1))


## 貫穿每一層的深井；與層無關。有回程保證的 chunk 不放。
func shaft(coord: Vector2i) -> Dictionary:
	var rate: float = _decks.get("shaft_rate", 0.0)
	if rate <= 0.0 or not _templates.has("shaft") or (is_multi() and link_chunk_for(coord) == coord):
		return {}
	var random: RandomNumberGenerator = _rng(["shaft", coord.x, coord.y])
	if random.randf() >= rate:
		return {}
	return _place(_templates["shaft"], SHAFT_COLUMNS, random)


## 這片樓板上的地洞、坡道或樓梯。深井另外由 shaft() 處理。
func slab_link(coord: Vector2i, slab: int) -> Dictionary:
	if not has_slab(slab) or not shaft(coord).is_empty():
		return {}
	var random: RandomNumberGenerator = _rng(["slab", coord.x, coord.y, slab])
	var guaranteed: bool = link_chunk_for(coord) == coord
	if not guaranteed and random.randf() >= float(_decks.get("link_rate", 0.0)):
		return {}
	var kinds: Array[String] = []
	var weights: PackedFloat32Array = []
	for kind: String in TWO_WAY if guaranteed else KINDS:
		if _templates.has(kind):
			kinds.append(kind)
			weights.append(_decks["links"].get(kind, 0.0))
	var pick: int = MapRandom.weighted(weights, random)
	if pick < 0:
		return {}
	return _place(_templates[kinds[pick]], EVEN_COLUMNS if posmod(slab, 2) == 0 else ODD_COLUMNS, random)


## 把連通件放進還是空的 plan：深井佔整根柱；否則本層可能是某個連通件的下端、另一個的上端。
func place(plan: ChunkPlan) -> void:
	var column: Dictionary = shaft(plan.coord)
	if not column.is_empty():
		_add(plan, column, ChunkPlan.PlacedRoom.LINK_SHAFT)
		return
	_add(plan, slab_link(plan.coord, plan.deck), ChunkPlan.PlacedRoom.LINK_LOWER)
	_add(plan, slab_link(plan.coord, plan.deck - 1), ChunkPlan.PlacedRoom.LINK_UPPER)


func _add(plan: ChunkPlan, entry: Dictionary, side: int) -> void:
	if entry.is_empty():
		return
	var template: Dictionary = entry["template"]
	var sockets: Array = template["sockets"]
	if side == ChunkPlan.PlacedRoom.LINK_UPPER:
		sockets = template.get("sockets_top", sockets)
	var room: ChunkPlan.PlacedRoom = ChunkPlan.PlacedRoom.new()
	room.template = template
	room.rotation = entry["turn"]
	room.rect = entry["rect"]
	room.sockets = RoomPlacer.turned_sockets(sockets, template["footprint"], room.rotation, room.rect.position)
	# 兩端用同一個 seed，上下層看到的是同一個東西
	room.seed = entry["seed"]
	room.link_side = side
	plan.add_room(room)


## 只放在 chunk 內部，不碰邊緣，因此不會擋住邊界開口。
func _place(templates: Array, columns: Vector2i, random: RandomNumberGenerator) -> Dictionary:
	var weights: PackedFloat32Array = []
	for room: Dictionary in templates:
		weights.append(room.get("weight", 10))
	var index: int = MapRandom.weighted(weights, random)
	if index < 0:
		return {}
	var template: Dictionary = templates[index]
	var turn: int = RoomPlacer.pick_turn(template, random)
	var size: Vector2i = RoomPlacer.turned_size(template, turn)
	var pos: Vector2i = Vector2i(random.randi_range(columns.x, columns.y + 1 - size.x), random.randi_range(1, MapGenerator.SIZE - 1 - size.y))
	return {"template": template, "turn": turn, "rect": Rect2i(pos, size), "seed": random.randi()}


func _rng(parts: Array) -> RandomNumberGenerator:
	var key: Array = [_world_seed, _level["id"]]
	key.append_array(parts)
	return MapRandom.rng(key)
