extends RefCounted
## 單件家具（桌、椅、沙發）。畫在以占地中心為原點、寬 size.x、深 size.y 的範圍內，正面朝 -Z。
## 回傳碰撞高度；一律至少 1 m，免得膠囊碰撞體滑上矮家具。
## batch.fine 為 false 時只用方盒。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")
const PropBeds: GDScript = preload("res://src/props/prop_beds.gd")

const BLOCKING: float = 1.0


static func build(style: String, batch: PropBatch, size: Vector2) -> float:
	match style:
		"bed":
			PropBeds.bed(batch, size)
		"ward_bed":
			return PropBeds.ward_bed(batch, size)
		"exam_bed":
			PropBeds.exam_bed(batch, size)
		"gurney":
			PropBeds.gurney(batch, size)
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


## 鐵管腳的椅子，後腳往上延伸撐住椅背。
static func chair(batch: PropBatch) -> void:
	if not batch.fine:
		batch.box(Vector3(0, 0.45, 0), Vector3(0.44, 0.05, 0.44))
		batch.box(Vector3(0, 0.72, 0.2), Vector3(0.44, 0.46, 0.05))
		for x: float in [-0.2, 0.2]:
			batch.box(Vector3(x, 0.215, 0), Vector3(0.04, 0.43, 0.4), "trim")
		return
	batch.soft(Vector3(0, 0.45, -0.01), Vector3(0.44, 0.05, 0.43), "prop", 0.022)
	batch.soft(Vector3(0, 0.76, 0.19), Vector3(0.43, 0.24, 0.035), "prop", 0.016)
	for x: float in [-0.19, 0.19]:
		batch.pipe(Vector3(x, 0, 0.19), Vector3(x, 0.86, 0.215), 0.017)
		batch.pipe(Vector3(x, 0, -0.18), Vector3(x, 0.43, -0.18), 0.017)


static func _chair_at(batch: PropBatch, offset: Vector3, turn: int) -> void:
	batch.push(offset, turn)
	chair(batch)
	batch.pop()


static func _table(batch: PropBatch, center: Vector3, size: Vector2, height: float) -> void:
	batch.soft(center + Vector3(0, height, 0), Vector3(size.x, 0.05, size.y), "prop", 0.014)
	for x: float in [-1.0, 1.0]:
		if not batch.fine:
			batch.box(center + Vector3(x * (size.x * 0.5 - 0.06), height * 0.5, 0), Vector3(0.05, height - 0.05, size.y - 0.1), "trim")
			continue
		for z: float in [-1.0, 1.0]:
			_leg(batch, center + Vector3(x * (size.x * 0.5 - 0.055), 0, z * (size.y * 0.5 - 0.055)), height - 0.02)


static func _leg(batch: PropBatch, at: Vector3, height: float) -> void:
	batch.pipe(at, at + Vector3(0, height, 0), 0.024)


## 辦公桌：螢幕背向玩家進房的方向，椅子在桌子後側。
static func _desk(batch: PropBatch, size: Vector2, top: Vector2, boss: bool) -> void:
	var z: float = -size.y * 0.5 + top.y * 0.5
	var seat: Vector3 = Vector3(0, 0, size.y * 0.5 - 0.24)
	if not batch.fine:
		_table(batch, Vector3(0, 0, z), top, 0.73)
		batch.box(Vector3(0, 0.79, z - 0.12), Vector3(0.18, 0.08, 0.14), "trim")
		batch.box(Vector3(0, 0.98, z - 0.14), Vector3(0.52, 0.32, 0.04), "trim")
		batch.box(Vector3(0, 0.765, z + 0.12), Vector3(0.42, 0.02, 0.15), "trim")
	else:
		batch.soft(Vector3(0, 0.73, z), Vector3(top.x, 0.05, top.y), "prop", 0.016)
		for side: float in [-1.0, 1.0]:
			_leg(batch, Vector3(-top.x * 0.5 + 0.055, 0, z + side * (top.y * 0.5 - 0.055)), 0.71)
		_drawers(batch, Vector3(top.x * 0.5 - 0.23, 0, z), top.y - 0.08)
		_computer(batch, z)
	_chair_at(batch, seat, 0)
	if boss:
		batch.soft(Vector3(0, 0.4, z - top.y * 0.5 + 0.06), Vector3(top.x - 0.12, 0.6, 0.04), "prop", 0.012)
		batch.soft(seat + Vector3(0, 1.1, 0.2), Vector3(0.44, 0.34, 0.07), "prop", 0.03)


## 桌下的抽屜櫃，抽屜朝使用者（+Z）。
static func _drawers(batch: PropBatch, base: Vector3, depth: float) -> void:
	batch.box(base + Vector3(0, 0.38, 0), Vector3(0.38, 0.64, depth))
	var front: float = depth * 0.5 + 0.002
	for i: int in 3:
		var y: float = 0.2 + i * 0.19
		batch.plate(base + Vector3(0, y + 0.095, front), Vector2(0.36, 0.012), 1)
		batch.box(base + Vector3(0, y + 0.02, front + 0.008), Vector3(0.11, 0.022, 0.016), "trim")


## 映像管螢幕、鍵盤與滑鼠。
static func _computer(batch: PropBatch, z: float) -> void:
	batch.lathe(Vector3(0, 0.755, z - 0.13), PackedVector2Array([Vector2(0.11, 0), Vector2(0.03, 0.03), Vector2(0.03, 0.07)]), 8, "prop")
	batch.soft(Vector3(0, 0.98, z - 0.11), Vector3(0.46, 0.35, 0.09), "prop", 0.022)
	batch.soft(Vector3(0, 0.97, z - 0.22), Vector3(0.34, 0.27, 0.16), "prop", 0.06)
	batch.plate(Vector3(0, 0.988, z - 0.063), Vector2(0.39, 0.27), 1)
	batch.soft(Vector3(-0.03, 0.767, z + 0.12), Vector3(0.42, 0.024, 0.15), "trim", 0.008)
	batch.box(Vector3(0.26, 0.768, z + 0.12), Vector3(0.06, 0.028, 0.1), "trim")


static func _lamp(batch: PropBatch, base: Vector3) -> void:
	batch.lathe(base, PackedVector2Array([Vector2(0.08, 0), Vector2(0.075, 0.025), Vector2(0.02, 0.04)]), 10, "trim")
	batch.pipe(base, base + Vector3(0, 0.34, 0), 0.012)
	batch.lathe(base, PackedVector2Array([Vector2(0.125, 0.32), Vector2(0.075, 0.45), Vector2(0.05, 0.465), Vector2(0, 0.47)]), 14, "prop")


static func _school_desks(batch: PropBatch, size: Vector2) -> void:
	var width: float = minf(0.65, size.x * 0.5 - 0.08)
	for x: float in [-size.x * 0.25, size.x * 0.25]:
		var desk: Vector3 = Vector3(x, 0, -size.y * 0.5 + 0.23)
		_table(batch, desk, Vector2(width, 0.46), 0.7)
		if batch.fine:
			# 桌面下的置物斗
			batch.box(desk + Vector3(0, 0.6, 0), Vector3(width - 0.12, 0.015, 0.34), "trim")
		_chair_at(batch, Vector3(x, 0, size.y * 0.5 - 0.24), 0)


static func _dining_table(batch: PropBatch, size: Vector2) -> void:
	_table(batch, Vector3.ZERO, Vector2(size.x, minf(0.75, size.y - 0.5)), 0.74)
	for z: float in [-1.0, 1.0]:
		var at: float = z * (size.y * 0.5 - 0.15)
		batch.soft(Vector3(0, 0.45, at), Vector3(size.x, 0.05, 0.28), "prop", 0.02)
		for x: float in [-1.0, 1.0]:
			var end: float = x * (size.x * 0.5 - 0.15)
			if not batch.fine:
				batch.box(Vector3(end, 0.21, at), Vector3(0.05, 0.43, 0.24), "trim")
				continue
			for side: float in [-0.09, 0.09]:
				_leg(batch, Vector3(end, 0, at + side), 0.43)


## 鋪好桌巾的圓桌與四張椅子。
static func _banquet_table(batch: PropBatch, size: Vector2) -> void:
	var half: float = minf(size.x, size.y) * 0.5
	var radius: float = maxf(0.25, half - 0.4)
	if not batch.fine:
		batch.pipe(Vector3(0, 0.03, 0), Vector3(0, 0.74, 0), radius, 8, "prop", true)
		batch.box(Vector3(0, 0.82, 0), Vector3(0.08, 0.16, 0.08), "trim")
	else:
		batch.drape(Vector3.ZERO, radius, 0.75)
		# 中央的花瓶
		batch.lathe(Vector3(0, 0.75, 0), PackedVector2Array([Vector2(0.04, 0), Vector2(0.065, 0.06), Vector2(0.025, 0.14), Vector2(0.032, 0.18), Vector2(0, 0.18)]), 8)
	var reach: float = half - 0.23
	for turn: int in 4:
		batch.push(Vector3.ZERO, turn)
		_chair_at(batch, Vector3(0, 0, reach), 0)
		batch.pop()


static func _break_table(batch: PropBatch, size: Vector2) -> void:
	var across: float = minf(0.7, size.y)
	if not batch.fine:
		_table(batch, Vector3.ZERO, Vector2(0.7, across), 0.74)
		batch.box(Vector3(0.12, 0.815, -0.08), Vector3(0.08, 0.1, 0.08), "trim")
	else:
		# 獨腳圓桌與馬克杯
		var r: float = across * 0.5
		batch.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0, 0.715), Vector2(r - 0.015, 0.715), Vector2(r, 0.73), Vector2(r, 0.75), Vector2(r - 0.015, 0.765), Vector2(0, 0.765)]), 16, "prop")
		batch.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.22, 0), Vector2(0.21, 0.02), Vector2(0.045, 0.05), Vector2(0.035, 0.715)]), 10)
		batch.lathe(Vector3(0.12, 0.765, -0.08), PackedVector2Array([Vector2(0.036, 0), Vector2(0.042, 0.095), Vector2(0.036, 0.095), Vector2(0.034, 0.02), Vector2(0, 0.02)]), 8)
		batch.torus(Vector3(0.165, 0.815, -0.08), Vector3.BACK, 0.025, 0.007, 8, 4)
	var reach: float = size.x * 0.5 - 0.23
	_chair_at(batch, Vector3(-reach, 0, 0), 3)
	_chair_at(batch, Vector3(reach, 0, 0), 1)


static func _armchair(batch: PropBatch, size: Vector2) -> void:
	if not batch.fine:
		batch.box(Vector3(0, 0.22, -0.02), Vector3(size.x - 0.3, 0.44, size.y - 0.2))
		batch.box(Vector3(0, 0.6, size.y * 0.5 - 0.1), Vector3(size.x, 0.76, 0.2))
		for x: float in [-1.0, 1.0]:
			batch.box(Vector3(x * (size.x * 0.5 - 0.08), 0.33, -0.08), Vector3(0.16, 0.62, size.y - 0.18))
		return
	batch.soft(Vector3(0, 0.22, -0.02), Vector3(size.x - 0.3, 0.24, size.y - 0.16), "prop", 0.03)
	batch.soft(Vector3(0, 0.39, -0.09), Vector3(size.x - 0.32, 0.14, size.y - 0.3), "prop", 0.06)
	batch.soft(Vector3(0, 0.56, size.y * 0.5 - 0.09), Vector3(size.x, 0.86, 0.17), "prop", 0.075)
	batch.soft(Vector3(0, 0.69, size.y * 0.5 - 0.21), Vector3(size.x - 0.34, 0.42, 0.14), "prop", 0.065)
	for x: float in [-1.0, 1.0]:
		# 扶手插進椅背，兩者之間才不會裂一道縫
		batch.soft(Vector3(x * (size.x * 0.5 - 0.085), 0.37, -0.035), Vector3(0.17, 0.54, size.y - 0.09), "prop", 0.075)
		for z: float in [-size.y * 0.5 + 0.13, size.y * 0.5 - 0.08]:
			batch.lathe(Vector3(x * (size.x * 0.5 - 0.09), 0, z), PackedVector2Array([Vector2(0.018, 0), Vector2(0.032, 0.11)]), 6)


static func _waiting_chairs(batch: PropBatch, size: Vector2) -> void:
	var count: int = maxi(1, floori(size.x / 0.56))
	var step: float = size.x / count
	var back: float = size.y * 0.5 - 0.08
	for i: int in count:
		var x: float = -size.x * 0.5 + (i + 0.5) * step
		batch.soft(Vector3(x, 0.45, -0.02), Vector3(0.48, 0.06, 0.45), "prop", 0.027)
		batch.soft(Vector3(x, 0.74, back), Vector3(0.48, 0.42, 0.05), "prop", 0.022)
		if batch.fine:
			batch.box(Vector3(x, 0.5, back), Vector3(0.07, 0.18, 0.03), "trim")
	if not batch.fine:
		batch.box(Vector3(0, 0.38, 0.1), Vector3(size.x, 0.06, 0.08), "trim")
		for x: float in [-1.0, 1.0]:
			batch.box(Vector3(x * (size.x * 0.5 - 0.2), 0.18, 0.1), Vector3(0.06, 0.36, 0.4), "trim")
		return
	batch.pipe(Vector3(-size.x * 0.5, 0.38, 0.1), Vector3(size.x * 0.5, 0.38, 0.1), 0.035, 8, "trim", true)
	for x: float in [-1.0, 1.0]:
		var at: float = x * (size.x * 0.5 - 0.2)
		batch.pipe(Vector3(at, 0.04, 0.1), Vector3(at, 0.38, 0.1), 0.028, 8)
		batch.soft(Vector3(at, 0.025, 0.04), Vector3(0.06, 0.05, 0.42), "trim", 0.02)
