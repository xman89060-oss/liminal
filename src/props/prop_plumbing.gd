extends RefCounted
## 鍋爐、天花板管線、閥門。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")

## 與 PropFixtures.WALL_GAP 相同
const WALL_GAP: float = 0.14
## 鍋爐封頭凸出的深度（相對半徑）
const DISH: float = 0.32


## 臥式鍋爐排：圓弧封頭、焊道箍、鞍座、上接立管，下面一條回水管。回傳碰撞高度。
## 槽體是最顯眼的部分，省料模式也保持圓順。
static func boiler(batch: PropBatch, length: float, width: float, ceiling: float) -> float:
	var radius: float = minf(width * 0.5, 0.55)
	var y: float = radius + 0.22
	var count: int = maxi(1, floori((length + 0.5) / 3.5))
	var step: float = length / count
	var tank: float = step - 0.35
	for i: int in count:
		var x: float = -length * 0.5 + (i + 0.5) * step
		_tank(batch, Vector3(x, y, 0), radius, tank)
		for end: float in [-1.0, 1.0]:
			_saddle(batch, x + end * tank * 0.27, y, radius)
		_riser(batch, x, y + radius, ceiling)
		if batch.fine:
			_fittings(batch, Vector3(x, y, 0), radius)
	batch.pipe(Vector3(-length * 0.5, 0.14, 0), Vector3(length * 0.5, 0.14, 0), 0.07, 8, "trim", true)
	if batch.fine:
		for i: int in count + 1:
			var x: float = clampf(-length * 0.5 + i * step, -length * 0.5 + 0.025, length * 0.5 - 0.025)
			batch.ring(Vector3(x, 0.14, 0), Vector3.RIGHT, 0.07, 0.035, 0.05, 8)
	return y + radius


## 沿 X 的槽體，兩端是橢圓弧封頭。
static func _tank(batch: PropBatch, center: Vector3, radius: float, length: float) -> void:
	var dish: float = radius * DISH
	var half: float = length * 0.5
	var steps: int = 3 if batch.fine else 2
	var profile: PackedVector2Array = PackedVector2Array()
	for i: int in steps + 1:
		var angle: float = PI * 0.5 * i / steps
		profile.append(Vector2(radius * sin(angle), -half + dish * (1.0 - cos(angle))))
	for i: int in steps + 1:
		var angle: float = PI * 0.5 * (steps - i) / steps
		profile.append(Vector2(radius * sin(angle), half - dish * (1.0 - cos(angle))))
	var sides: int = 18 if batch.fine else 16
	batch.lathe(center, profile, sides, "prop", Vector3.RIGHT)
	for end: float in [-1.0, 1.0]:
		var at: Vector3 = center + Vector3(end * (half - dish - 0.035), 0, 0)
		if batch.fine:
			batch.ring(at, Vector3.RIGHT, radius - 0.004, 0.024, 0.07, sides)
		else:
			batch.lathe(at, PackedVector2Array([Vector2(radius + 0.018, -0.035), Vector2(radius + 0.018, 0.035)]), sides, "trim", Vector3.RIGHT)


## 槽底的鞍座：腹板、底板與貼著槽身的弧形墊板。
static func _saddle(batch: PropBatch, x: float, y: float, radius: float) -> void:
	var top: float = y - radius * 0.86
	batch.box(Vector3(x, top * 0.5, 0), Vector3(0.09, top, radius * 1.2), "trim")
	if not batch.fine:
		return
	batch.box(Vector3(x, 0.015, 0), Vector3(0.2, 0.03, radius * 1.5), "trim")
	for i: int in 3:
		var from: float = deg_to_rad(-48.0 + i * 32.0)
		var to: float = deg_to_rad(-48.0 + (i + 1) * 32.0)
		batch.pipe(Vector3(x, y - cos(from) * (radius + 0.02), sin(from) * (radius + 0.02)), Vector3(x, y - cos(to) * (radius + 0.02), sin(to) * (radius + 0.02)), 0.035)


static func _riser(batch: PropBatch, x: float, from: float, ceiling: float) -> void:
	batch.pipe(Vector3(x, from - 0.03, 0), Vector3(x, ceiling, 0), 0.09, 10)
	if batch.fine:
		batch.ring(Vector3(x, from + 0.035, 0), Vector3.UP, 0.09, 0.055, 0.045, 10)
		batch.ring(Vector3(x, lerpf(from, ceiling, 0.5), 0), Vector3.UP, 0.09, 0.045, 0.07, 10)


## 側面的控制盒與壓力表。
static func _fittings(batch: PropBatch, center: Vector3, radius: float) -> void:
	var side: float = radius * 0.94
	batch.soft(center + Vector3(0.35, radius * 0.35, side), Vector3(0.2, 0.22, 0.1), "trim", 0.02)
	_gauge(batch, center + Vector3(-0.3, radius * 0.42, side), 0.085)
	batch.pipe(center + Vector3(0.35, radius * 0.35 - 0.11, side), center + Vector3(0.35, -center.y + 0.14, side), 0.016)


## 壓力表，面朝 +Z；center 在短管根部。
static func _gauge(batch: PropBatch, center: Vector3, radius: float) -> void:
	batch.pipe(center, center + Vector3(0, 0, 0.07), 0.018)
	batch.lathe(center + Vector3(0, 0, 0.06), PackedVector2Array([Vector2(radius, 0), Vector2(radius, 0.035), Vector2(radius * 0.8, 0.05)]), 10, "trim", Vector3.BACK)
	batch.lathe(center + Vector3(0, 0, 0.105), PackedVector2Array([Vector2(radius * 0.82, 0), Vector2(0, 0)]), 10, "prop", Vector3.BACK)
	batch.plate(center + Vector3(0.018, 0.018, 0.108), Vector2(0.045, 0.008), 1)


## 沿房間長邊的天花板管線；高度在門框之上，不需要碰撞。
## 一個 chunk 有上百個小房間，這裡的接頭只能少量。
static func pipes(batch: PropBatch, room: ChunkPlan.PlacedRoom, cell: float, ceiling: float, crossing: bool, random: RandomNumberGenerator) -> void:
	var size: Vector2 = Vector2(room.rect.size) * cell
	var start: Vector2 = Vector2(room.rect.position) * cell
	var turned: bool = size.y > size.x
	var length: float = maxf(size.x, size.y)
	var span: float = minf(size.x, size.y)
	var center: Vector2 = start + size * 0.5
	batch.place(Vector3(center.x, 0, center.y), 1 if turned else 0)
	var side: float = -1.0 if random.randi_range(0, 1) == 0 else 1.0
	# 放在側邊，避開格子中央的燈
	var z: float = side * (span * 0.5 - 0.22)
	var runs: Array = [[z, ceiling - 0.12, 0.09], [z - side * 0.28, ceiling - 0.09, 0.05], [-z, ceiling - 0.14, 0.06]]
	for i: int in runs.size():
		if i == 2 and random.randf() < 0.5:
			continue
		var run: Array = runs[i]
		var sides: int = (10 if i == 0 else 8) if batch.fine else 6
		batch.pipe(Vector3(-length * 0.5 + 0.02, run[1], run[0]), Vector3(length * 0.5 - 0.02, run[1], run[0]), run[2], sides)
	# 主管的法蘭，隔一間放一個
	if batch.fine and posmod(room.rect.position.x + room.rect.position.y, 2) == 0:
		batch.ring(Vector3(-length * 0.5 + 0.15, ceiling - 0.12, z), Vector3.RIGHT, 0.088, 0.026, 0.06, 8)
	for i: int in roundi(length / cell):
		var x: float = -length * 0.5 + (i + 0.5) * cell
		if not batch.fine:
			batch.box(Vector3(x, ceiling - 0.1, z - side * 0.13), Vector3(0.07, 0.2, 0.5), "trim")
			continue
		# 吊架：管下的橫擔與一根吊桿
		batch.box(Vector3(x, ceiling - 0.23, z - side * 0.13), Vector3(0.05, 0.025, 0.52), "trim")
		batch.box(Vector3(x, ceiling - 0.115, z - side * 0.38), Vector3(0.02, 0.23, 0.02), "trim")
	if crossing:
		for x: float in [-0.3, 0.25]:
			var at: float = x * length * 0.5
			batch.pipe(Vector3(at, ceiling - 0.2, -span * 0.5 + 0.02), Vector3(at, ceiling - 0.2, span * 0.5 - 0.02), 0.07, 8)
			if batch.fine:
				for end: float in [-1.0, 1.0]:
					batch.ring(Vector3(at, ceiling - 0.2, end * (span * 0.5 - 0.14)), Vector3.BACK, 0.068, 0.025, 0.05, 8)


## 閥門間：貼牆的直管與轉輪，正面朝房內。
static func valve(batch: PropBatch, ceiling: float) -> Dictionary:
	var z: float = -WALL_GAP - 0.14
	batch.pipe(Vector3(0, 0, z), Vector3(0, ceiling, z), 0.11, 16)
	var flanges: Array = [0.03, 0.62, 1.62, ceiling - 0.03] if batch.fine else [0.62, 1.62]
	for y: float in flanges:
		batch.ring(Vector3(0, y, z), Vector3.UP, 0.108, 0.04, 0.06, 12)
	batch.pipe(Vector3(0, 1.1, z - 0.08), Vector3(0, 1.1, z - 0.2), 0.035, 8)
	var wheel: Vector3 = Vector3(0, 1.1, z - 0.2)
	batch.torus(wheel, Vector3.BACK, 0.18, 0.022, 18 if batch.fine else 12, 5)
	for i: int in 4:
		var angle: float = PI * 0.25 + PI * 0.5 * i
		batch.pipe(wheel, wheel + Vector3(cos(angle), sin(angle), 0) * 0.175, 0.013)
	if batch.fine:
		batch.lathe(wheel + Vector3(0, 0, 0.02), PackedVector2Array([Vector2(0.05, 0), Vector2(0.045, 0.035), Vector2(0.02, 0.055), Vector2(0, 0.058)]), 10, "prop", Vector3.FORWARD)
		# 表面朝房內（-Z），所以轉半圈再畫
		batch.push(Vector3(0, 1.42, z - 0.1), 2)
		_gauge(batch, Vector3.ZERO, 0.08)
		batch.pop()
	return {"depth": 0.36, "height": ceiling}
