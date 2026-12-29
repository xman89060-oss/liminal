class_name PassageBuilder
extends RefCounted
## 五種通道的外觀與觸發區。外觀只看 passage_kind，絕不讀 passage_to：走進去之前不能知道通往哪裡。

const DOOR_HEIGHT: float = 2.1
## 門框中心相對於整組（含推到牆邊的門板）的偏移
const DOOR_OFFSET: float = -0.5
const CAB_HEIGHT: float = 2.45
const CAB_DEPTH: float = 1.3
const STAIR_RUN: float = 1.8
const STAIR_RISE: float = 1.0
const STAIR_STEPS: int = 6
const STAIR_HALF_WIDTH: float = 0.6
const STAIR_WALL_HEIGHT: float = 2.6
const HOLE_POINTS: int = 14
const HOLE_TRIGGER_RADIUS: float = 0.35
## 錯色牆相對於原牆色的色相偏移
const WRONG_HUE_SHIFT: float = 0.3
const WRONG_MIN_SATURATION: float = 0.3

static var _void: StandardMaterial3D
static var _glow: StandardMaterial3D
## "樓層 id/牆色" -> 錯色牆材質。產生貼圖要十幾毫秒，同一個世界只做一次。
static var _wrong_walls: Dictionary = {}


static func build(plan: ChunkPlan, level: Dictionary, look: LevelLook) -> Node3D:
	if plan.passage_room < 0:
		return null
	var cell_size: float = level["cell_size"]
	var height: float = float(level["height"]) * float(plan.rooms[plan.passage_room].template.get("height_scale", 1.0))
	var root: Node3D = Node3D.new()
	root.name = "Passage"
	var pivot: Node3D = Node3D.new()
	pivot.name = "Pivot"
	pivot.transform = PassagePlacement.find(plan, level)
	root.add_child(pivot)

	var mesh: PassageMesh = PassageMesh.new()
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	var trigger: PassageTrigger = PassageTrigger.new(plan)
	var back: float = PassagePlacement.inset(cell_size)
	match plan.passage_kind:
		"door":
			_door(mesh, trigger, look, back, height)
		"elevator":
			_elevator(mesh, body, trigger, look, back, height)
		"stairs":
			_stairs(mesh, body, trigger, look, back, height)
		"wall":
			_wall(mesh, trigger, level, back, height)
		"hole":
			_hole(mesh, trigger, look, MapRandom.rng([plan.rooms[plan.passage_room].seed, "hole"]))
		_:
			push_error("PassageBuilder: 未知通道外觀 %s" % plan.passage_kind)
	pivot.add_child(mesh.commit())
	if body.get_child_count() > 0:
		pivot.add_child(body)
	else:
		body.free()
	pivot.add_child(trigger)
	return root


## 敞開的門框，裡面全黑；門板推到旁邊貼著牆。
static func _door(mesh: PassageMesh, trigger: PassageTrigger, look: LevelLook, back: float, height: float) -> void:
	var top: float = minf(DOOR_HEIGHT, height - 0.1)
	var x: float = DOOR_OFFSET
	var trim: Material = look.material("trim")
	var prop: Material = look.material("prop")
	mesh.box(_void_material(), Vector3(x, top / 2.0, back + 0.005), Vector3(1.0, top, 0.01))
	for side: float in [-0.55, 0.55]:
		mesh.box(trim, Vector3(x + side, top / 2.0, back + 0.06), Vector3(0.1, top, 0.12))
	mesh.box(trim, Vector3(x, top + 0.05, back + 0.06), Vector3(1.2, 0.1, 0.12))
	mesh.box(prop, Vector3(x + 1.1, top / 2.0, back + 0.03), Vector3(0.98, top - 0.02, 0.05))
	mesh.box(trim, Vector3(x + 1.47, 1.0, back + 0.08), Vector3(0.12, 0.04, 0.05))
	_add_box_shape(trigger, Vector3(x, 1.0, back + 0.13), Vector3(0.8, 1.9, 0.25))


## 凸出牆面的電梯廂，門開著，裡面亮著。
static func _elevator(mesh: PassageMesh, body: StaticBody3D, trigger: PassageTrigger, look: LevelLook, back: float, height: float) -> void:
	var cab: float = minf(CAB_HEIGHT, height - 0.02)
	var door: float = minf(DOOR_HEIGHT, cab - 0.15)
	var front: float = back + CAB_DEPTH
	var prop: Material = look.material("prop")
	var trim: Material = look.material("trim")
	mesh.box(prop, Vector3(0.0, cab / 2.0, back + 0.02), Vector3(1.6, cab, 0.04))
	# 側板與頂板停在門框後面，外側面重疊會閃爍
	var depth: float = CAB_DEPTH - 0.08
	for side: float in [-1.0, 1.0]:
		var wall_center: Vector3 = Vector3(side * 0.85, cab / 2.0, back + depth / 2.0)
		mesh.box(prop, wall_center, Vector3(0.1, cab, depth))
		_add_box_shape(body, wall_center, Vector3(0.1, cab, depth))
		var jamb_center: Vector3 = Vector3(side * 0.75, door / 2.0, front - 0.04)
		mesh.box(trim, jamb_center, Vector3(0.3, door, 0.08))
		_add_box_shape(body, jamb_center, Vector3(0.3, door, 0.08))
		# 滑開後露出一小截的門扇
		mesh.box(prop, Vector3(side * 0.57, door / 2.0, front - 0.11), Vector3(0.1, door, 0.04))
	mesh.box(trim, Vector3(0.0, (door + cab) / 2.0, front - 0.04), Vector3(1.8, cab - door, 0.08))
	mesh.box(prop, Vector3(0.0, cab - 0.03, back + depth / 2.0), Vector3(1.8, 0.06, depth))
	mesh.box(trim, Vector3(0.0, 0.005, back + CAB_DEPTH / 2.0), Vector3(1.6, 0.01, CAB_DEPTH))
	mesh.box(_glow_material(), Vector3(0.0, cab - 0.07, back + CAB_DEPTH / 2.0), Vector3(0.6, 0.02, 0.4))
	mesh.box(prop, Vector3(0.75, 1.15, front + 0.01), Vector3(0.14, 0.3, 0.02))
	mesh.box(_glow_material(), Vector3(0.75, 1.2, front + 0.025), Vector3(0.04, 0.04, 0.01))
	_add_box_shape(trigger, Vector3(0.0, 0.95, back + 0.35), Vector3(1.0, 1.9, 0.5))


## 兩面牆夾著往上的樓梯，盡頭一片漆黑。踏上兩階就觸發，頭不會先撞到天花板。
static func _stairs(mesh: PassageMesh, body: StaticBody3D, trigger: PassageTrigger, look: LevelLook, back: float, height: float) -> void:
	var front: float = back + STAIR_RUN
	var side_height: float = minf(STAIR_WALL_HEIGHT, height - 0.02)
	var steps: Material = look.material("floor")
	var walls: Material = look.material("pillar")
	var tread: float = STAIR_RUN / STAIR_STEPS
	for i: int in STAIR_STEPS:
		var top: float = STAIR_RISE * (i + 1) / STAIR_STEPS
		mesh.box(steps, Vector3(0.0, top / 2.0, front - tread * (i + 0.5)), Vector3(STAIR_HALF_WIDTH * 2.0, top, tread))
		mesh.box(look.material("trim"), Vector3(0.0, top - 0.01, front - tread * i - 0.02), Vector3(STAIR_HALF_WIDTH * 2.0, 0.025, 0.05))
	for side: float in [-1.0, 1.0]:
		var center: Vector3 = Vector3(side * (STAIR_HALF_WIDTH + 0.075), side_height / 2.0, back + STAIR_RUN / 2.0)
		mesh.box(walls, center, Vector3(0.15, side_height, STAIR_RUN))
		_add_box_shape(body, center, Vector3(0.15, side_height, STAIR_RUN))
	if side_height > DOOR_HEIGHT + 0.1:
		mesh.box(walls, Vector3(0.0, (DOOR_HEIGHT + side_height) / 2.0, front - 0.05), Vector3(STAIR_HALF_WIDTH * 2.0, side_height - DOOR_HEIGHT, 0.1))
	mesh.box(_void_material(), Vector3(0.0, (STAIR_RISE + side_height) / 2.0, back + 0.005), Vector3(STAIR_HALF_WIDTH * 2.0, side_height - STAIR_RISE, 0.01))

	# 玩家不會爬台階，用斜面讓他走上去
	var ramp: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	var points: PackedVector3Array = PackedVector3Array()
	for x: float in [-STAIR_HALF_WIDTH, STAIR_HALF_WIDTH]:
		points.append_array([Vector3(x, 0.0, front), Vector3(x, 0.0, back), Vector3(x, STAIR_RISE, back)])
	ramp.points = points
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = ramp
	body.add_child(shape)
	_add_box_shape(trigger, Vector3(0.0, 1.0, back + 0.5), Vector3(1.1, 2.0, 1.0))


## 一整段顏色不對的牆。沒有碰撞，後面的牆本來就擋著。
static func _wall(mesh: PassageMesh, trigger: PassageTrigger, level: Dictionary, back: float, height: float) -> void:
	var width: float = float(level["cell_size"]) - back * 2.0
	mesh.box(wrong_wall_material(level), Vector3(0.0, height / 2.0, back), Vector3(width, height, 0.02))
	_add_box_shape(trigger, Vector3(0.0, 1.0, back + 0.1), Vector3(width - 0.3, 2.0, 0.2))


## 地板上一個不規則的黑洞，邊緣是翻起的碎地板。
static func _hole(mesh: PassageMesh, trigger: PassageTrigger, look: LevelLook, random: RandomNumberGenerator) -> void:
	var inner: PackedVector3Array = PackedVector3Array()
	var outer: PackedVector3Array = PackedVector3Array()
	for i: int in HOLE_POINTS:
		# 角度遞增在俯視時是順時針
		var direction: Vector3 = Vector3.RIGHT.rotated(Vector3.DOWN, TAU * i / HOLE_POINTS)
		var radius: float = PassagePlacement.HOLE_RADIUS * random.randf_range(0.8, 0.85)
		inner.append(direction * radius + Vector3(0.0, 0.012, 0.0))
		outer.append(direction * (radius + random.randf_range(0.03, 0.12)) + Vector3(0.0, 0.006, 0.0))
	for i: int in HOLE_POINTS:
		var next: int = (i + 1) % HOLE_POINTS
		mesh.triangle(_void_material(), Vector3(0.0, 0.012, 0.0), inner[i], inner[next], Vector3.UP)
		mesh.quad(look.material("trim"), [inner[i], outer[i], outer[next], inner[next]], Vector3.UP)

	var cylinder: CylinderShape3D = CylinderShape3D.new()
	cylinder.radius = HOLE_TRIGGER_RADIUS
	cylinder.height = 0.4
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = cylinder
	shape.position.y = 0.2
	trigger.add_child(shape)


static func wrong_color(wall: Color) -> Color:
	return Color.from_hsv(fposmod(wall.h + WRONG_HUE_SHIFT, 1.0), maxf(wall.s, WRONG_MIN_SATURATION), wall.v * 0.92)


## 和原本的牆同圖樣、只有顏色不同。
static func wrong_wall_material(level: Dictionary) -> Material:
	var theme: Dictionary = level.get("theme", {})
	var key: String = "%s/%s" % [level.get("id", ""), theme.get("wall", "")]
	if not _wrong_walls.has(key):
		var altered: Dictionary = level.duplicate(true)
		var original: Color = Color.from_string(str(theme.get("wall", "")), Color(0.6, 0.6, 0.6))
		altered["theme"] = theme.duplicate()
		altered["theme"]["wall"] = "#" + wrong_color(original).to_html(false)
		_wrong_walls[key] = LevelLook.create(altered).material("wall")
	return _wrong_walls[key]


static func _void_material() -> StandardMaterial3D:
	if _void == null:
		_void = StandardMaterial3D.new()
		_void.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_void.albedo_color = Color.BLACK
	return _void


static func _glow_material() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.albedo_color = Color(1.0, 0.95, 0.8)
	return _glow


static func _add_box_shape(target: CollisionObject3D, center: Vector3, size: Vector3) -> void:
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = box
	shape.position = center
	target.add_child(shape)
