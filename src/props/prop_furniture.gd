extends RefCounted
## 單件家具（桌、床、椅）。畫在以占地中心為原點、寬 size.x、深 size.y 的範圍內，正面朝 -Z。
## 回傳碰撞高度；一律至少 1 m，免得膠囊碰撞體滑上矮家具。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")

const BLOCKING: float = 1.0


static func build(style: String, batch: PropBatch, size: Vector2) -> float:
	match style:
		"bed":
			_bed(batch, size)
		"ward_bed":
			return _ward_bed(batch, size)
		"exam_bed":
			_exam_bed(batch, size)
		"gurney":
			_gurney(batch, size)
		"waiting_chairs":
			_waiting_chairs(batch, size)
		"school_desks":
			_school_desks(batch, size)
		"dining_table":
			_dining_table(batch, size)
		"banquet_table":
			_banquet_table(batch, size)
		"armchair":
			_armchair(batch, size)
		"break_table":
			_break_table(batch, size)
		"manager_desk":
			_desk(batch, size, Vector2(size.x, 0.8), true)
		"office_desk":
			_desk(batch, size, Vector2(size.x, 0.7), false)
		"lamp_desk":
			_desk(batch, size, Vector2(size.x, 0.7), false)
			_lamp(batch, Vector3(-size.x * 0.32, 0.76, -size.y * 0.5 + 0.3))
		_:
			_table(batch, Vector3(0, 0, -size.y * 0.5 + 0.35), Vector2(size.x, 0.7), 0.74)
			_chair_at(batch, Vector3(0, 0, size.y * 0.5 - 0.24), 0)
	return BLOCKING


static func chair(batch: PropBatch) -> void:
	batch.box(Vector3(0, 0.45, 0), Vector3(0.44, 0.05, 0.44))
	batch.box(Vector3(0, 0.72, 0.2), Vector3(0.44, 0.46, 0.05))
	for x: float in [-0.2, 0.2]:
		batch.box(Vector3(x, 0.215, 0), Vector3(0.04, 0.43, 0.4), "trim")


static func _chair_at(batch: PropBatch, offset: Vector3, turn: int) -> void:
	batch.push(offset, turn)
	chair(batch)
	batch.pop()


static func _table(batch: PropBatch, center: Vector3, size: Vector2, height: float) -> void:
	batch.box(center + Vector3(0, height, 0), Vector3(size.x, 0.05, size.y))
	for x: float in [-1.0, 1.0]:
		batch.box(center + Vector3(x * (size.x * 0.5 - 0.06), height * 0.5, 0), Vector3(0.05, height - 0.05, size.y - 0.1), "trim")


## 辦公桌：螢幕背向玩家進房的方向，椅子在桌子後側。
static func _desk(batch: PropBatch, size: Vector2, top: Vector2, boss: bool) -> void:
	var z: float = -size.y * 0.5 + top.y * 0.5
	_table(batch, Vector3(0, 0, z), top, 0.73)
	batch.box(Vector3(0, 0.79, z - 0.12), Vector3(0.18, 0.08, 0.14), "trim")
	batch.box(Vector3(0, 0.98, z - 0.14), Vector3(0.52, 0.32, 0.04), "trim")
	batch.box(Vector3(0, 0.765, z + 0.12), Vector3(0.42, 0.02, 0.15), "trim")
	var seat: Vector3 = Vector3(0, 0, size.y * 0.5 - 0.24)
	_chair_at(batch, seat, 0)
	if boss:
		batch.box(Vector3(0, 0.4, z - top.y * 0.5 + 0.06), Vector3(top.x - 0.12, 0.6, 0.04))
		batch.box(seat + Vector3(0, 1.1, 0.2), Vector3(0.44, 0.34, 0.06))


static func _lamp(batch: PropBatch, base: Vector3) -> void:
	batch.box(base + Vector3(0, 0.02, 0), Vector3(0.14, 0.03, 0.14), "trim")
	batch.pipe(base, base + Vector3(0, 0.34, 0), 0.015, 5)
	batch.pipe(base + Vector3(0, 0.34, 0), base + Vector3(0, 0.46, 0), 0.11, 8, "prop", true)


static func _school_desks(batch: PropBatch, size: Vector2) -> void:
	var width: float = minf(0.65, size.x * 0.5 - 0.08)
	for x: float in [-size.x * 0.25, size.x * 0.25]:
		_table(batch, Vector3(x, 0, -size.y * 0.5 + 0.23), Vector2(width, 0.46), 0.7)
		_chair_at(batch, Vector3(x, 0, size.y * 0.5 - 0.24), 0)


static func _dining_table(batch: PropBatch, size: Vector2) -> void:
	_table(batch, Vector3.ZERO, Vector2(size.x, minf(0.75, size.y - 0.5)), 0.74)
	for z: float in [-1.0, 1.0]:
		var at: float = z * (size.y * 0.5 - 0.15)
		batch.box(Vector3(0, 0.45, at), Vector3(size.x, 0.05, 0.28))
		for x: float in [-1.0, 1.0]:
			batch.box(Vector3(x * (size.x * 0.5 - 0.15), 0.21, at), Vector3(0.05, 0.43, 0.24), "trim")


## 鋪好桌巾的圓桌與四張椅子。
static func _banquet_table(batch: PropBatch, size: Vector2) -> void:
	var half: float = minf(size.x, size.y) * 0.5
	var radius: float = maxf(0.25, half - 0.4)
	batch.pipe(Vector3(0, 0.03, 0), Vector3(0, 0.74, 0), radius, 8, "prop", true)
	batch.box(Vector3(0, 0.82, 0), Vector3(0.08, 0.16, 0.08), "trim")
	var reach: float = half - 0.23
	for turn: int in 4:
		batch.push(Vector3.ZERO, turn)
		_chair_at(batch, Vector3(0, 0, reach), 0)
		batch.pop()


static func _break_table(batch: PropBatch, size: Vector2) -> void:
	_table(batch, Vector3.ZERO, Vector2(0.7, minf(0.7, size.y)), 0.74)
	batch.box(Vector3(0.12, 0.815, -0.08), Vector3(0.08, 0.1, 0.08), "trim")
	var reach: float = size.x * 0.5 - 0.23
	_chair_at(batch, Vector3(-reach, 0, 0), 3)
	_chair_at(batch, Vector3(reach, 0, 0), 1)


static func _armchair(batch: PropBatch, size: Vector2) -> void:
	batch.box(Vector3(0, 0.22, -0.02), Vector3(size.x - 0.3, 0.44, size.y - 0.2))
	batch.box(Vector3(0, 0.6, size.y * 0.5 - 0.1), Vector3(size.x, 0.76, 0.2))
	for x: float in [-1.0, 1.0]:
		batch.box(Vector3(x * (size.x * 0.5 - 0.08), 0.33, -0.08), Vector3(0.16, 0.62, size.y - 0.18))


static func _waiting_chairs(batch: PropBatch, size: Vector2) -> void:
	var count: int = maxi(1, floori(size.x / 0.56))
	var step: float = size.x / count
	for i: int in count:
		var x: float = -size.x * 0.5 + (i + 0.5) * step
		batch.box(Vector3(x, 0.45, -0.02), Vector3(0.48, 0.06, 0.45))
		batch.box(Vector3(x, 0.74, size.y * 0.5 - 0.08), Vector3(0.48, 0.42, 0.05))
	batch.box(Vector3(0, 0.38, 0.1), Vector3(size.x, 0.06, 0.08), "trim")
	for x: float in [-1.0, 1.0]:
		batch.box(Vector3(x * (size.x * 0.5 - 0.2), 0.18, 0.1), Vector3(0.06, 0.36, 0.4), "trim")


## 床頭在 +Z。
static func _bed(batch: PropBatch, size: Vector2) -> void:
	var head: float = size.y * 0.5
	batch.box(Vector3(0, 0.2, 0), Vector3(size.x, 0.26, size.y), "trim")
	batch.box(Vector3(0, 0.43, -0.02), Vector3(size.x - 0.04, 0.2, size.y - 0.1))
	batch.box(Vector3(0, 0.57, head - 0.34), Vector3(size.x * 0.66, 0.1, 0.34))
	batch.box(Vector3(0, 0.55, head - 0.72), Vector3(size.x - 0.02, 0.03, 0.22), "trim")
	batch.box(Vector3(0, 0.55, head - 0.04), Vector3(size.x, 1.0, 0.07), "trim")


## 簾子整圈拉上，只看得到下方的床腳。
static func _ward_bed(batch: PropBatch, size: Vector2) -> float:
	var inner: Vector2 = size - Vector2(0.4, 0.3)
	batch.box(Vector3(0, 0.5, 0), Vector3(inner.x, 0.2, inner.y))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			batch.box(Vector3(x * (inner.x * 0.5 - 0.05), 0.2, z * (inner.y * 0.5 - 0.05)), Vector3(0.05, 0.4, 0.05), "trim")
			batch.box(Vector3(x * (size.x * 0.5 - 0.025), 1.03, z * (size.y * 0.5 - 0.025)), Vector3(0.05, 2.06, 0.05), "trim")
	for side: float in [-1.0, 1.0]:
		batch.box(Vector3(0, 1.18, side * (size.y * 0.5 - 0.025)), Vector3(size.x - 0.08, 1.66, 0.02))
		batch.box(Vector3(side * (size.x * 0.5 - 0.025), 1.18, 0), Vector3(0.02, 1.66, size.y - 0.08))
		batch.box(Vector3(0, 2.05, side * (size.y * 0.5 - 0.025)), Vector3(size.x, 0.03, 0.03), "trim")
		batch.box(Vector3(side * (size.x * 0.5 - 0.025), 2.05, 0), Vector3(0.03, 0.03, size.y), "trim")
	return 2.05


static func _exam_bed(batch: PropBatch, size: Vector2) -> void:
	var width: float = minf(0.7, size.x - 0.4)
	var x: float = -size.x * 0.5 + width * 0.5
	batch.box(Vector3(x, 0.72, 0), Vector3(width, 0.12, size.y))
	batch.box(Vector3(x, 0.83, size.y * 0.5 - 0.22), Vector3(width, 0.1, 0.4))
	for z: float in [-1.0, 1.0]:
		batch.box(Vector3(x, 0.33, z * (size.y * 0.5 - 0.15)), Vector3(width - 0.1, 0.66, 0.06), "trim")
	var stool: Vector3 = Vector3(size.x * 0.5 - 0.18, 0, 0)
	batch.pipe(stool, stool + Vector3(0, 0.46, 0), 0.04, 6)
	batch.pipe(stool + Vector3(0, 0.46, 0), stool + Vector3(0, 0.52, 0), 0.17, 8, "prop", true)


static func _gurney(batch: PropBatch, size: Vector2) -> void:
	batch.box(Vector3(0, 0.66, 0), Vector3(size.x, 0.05, size.y), "trim")
	batch.box(Vector3(0, 0.74, 0), Vector3(size.x - 0.06, 0.11, size.y - 0.06))
	batch.box(Vector3(0, 0.83, size.y * 0.5 - 0.22), Vector3(size.x - 0.2, 0.08, 0.3))
	for x: float in [-1.0, 1.0]:
		batch.box(Vector3(x * (size.x * 0.5 - 0.02), 0.88, 0), Vector3(0.025, 0.025, size.y * 0.55), "trim")
		for z: float in [-1.0, 1.0]:
			var leg: Vector3 = Vector3(x * (size.x * 0.5 - 0.06), 0, z * (size.y * 0.5 - 0.1))
			batch.box(leg + Vector3(0, 0.38, 0), Vector3(0.04, 0.52, 0.04), "trim")
			batch.box(leg + Vector3(0, 0.06, 0), Vector3(0.06, 0.12, 0.12), "trim")
