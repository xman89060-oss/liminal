extends RefCounted
## `aisles` 的長條設備：貨架、書架、檔案櫃、鍋爐、長會議桌、座椅排。
## 畫在長 length（沿 X）、寬 width（沿 Z）的範圍內；座椅面向 -Z。回傳碰撞高度。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")
const PropFurniture: GDScript = preload("res://src/props/prop_furniture.gd")

const BAY: float = 2.0


static func build(style: String, batch: PropBatch, length: float, width: float, ceiling: float, random: RandomNumberGenerator) -> float:
	match style:
		"bookshelf":
			return _bookshelf(batch, length, minf(width, 0.9), minf(2.3, ceiling - 0.2), random)
		"cabinets":
			return _cabinets(batch, length, minf(width, 1.1))
		"boiler":
			return _boiler(batch, length, width, ceiling)
		"meeting_table":
			return _meeting_table(batch, length, width)
		"seats":
			return _seats(batch, length, minf(width, 0.9))
	return _rack(batch, length, minf(width, 1.1), minf(2.3, ceiling - 0.2))


## 空貨架：只有立柱與層板。
static func _rack(batch: PropBatch, length: float, width: float, height: float) -> float:
	var bays: int = maxi(1, roundi(length / BAY))
	for i: int in bays + 1:
		var x: float = -length * 0.5 + 0.04 + i * (length - 0.08) / bays
		for z: float in [-1.0, 1.0]:
			batch.box(Vector3(x, height * 0.5, z * (width * 0.5 - 0.04)), Vector3(0.07, height, 0.07), "trim")
	for y: float in [0.16, 0.86, 1.56, height - 0.03]:
		batch.box(Vector3(0, y, 0), Vector3(length, 0.04, width))
	return height


static func _bookshelf(batch: PropBatch, length: float, width: float, height: float, random: RandomNumberGenerator) -> float:
	var bays: int = maxi(1, roundi(length / BAY))
	var step: float = length / bays
	batch.box(Vector3(0, height * 0.5, 0), Vector3(length, height, 0.04))
	for i: int in bays + 1:
		var x: float = -length * 0.5 + 0.025 + i * (length - 0.05) / bays
		batch.box(Vector3(x, height * 0.5, 0), Vector3(0.05, height, width))
	var boards: int = floori((height - 0.1) / 0.5) + 1
	for level: int in boards:
		var y: float = 0.06 + level * 0.5
		batch.box(Vector3(0, y, 0), Vector3(length, 0.035, width))
		if level == boards - 1:
			continue
		for bay: int in bays:
			for z: float in [-1.0, 1.0]:
				var run: float = random.randf_range(0.3, step - 0.15)
				var tall: float = random.randf_range(0.22, 0.36)
				var x: float = -length * 0.5 + bay * step + 0.06 + run * 0.5
				batch.box(Vector3(x, y + tall * 0.5, z * (width * 0.25 + 0.03)), Vector3(run, tall, width * 0.4), "trim")
	return height


## 兩排背對背的檔案櫃，抽屜用薄片表現。
static func _cabinets(batch: PropBatch, length: float, width: float) -> float:
	var height: float = 1.4
	batch.box(Vector3(0, height * 0.5, 0), Vector3(length, height, width))
	var count: int = maxi(1, floori(length / 0.6))
	var step: float = length / count
	for side: int in [-1, 1]:
		var z: float = side * (width * 0.5 + 0.004)
		for i: int in count:
			var x: float = -length * 0.5 + (i + 0.5) * step
			batch.plate(Vector3(x - step * 0.5 + 0.008, height * 0.5, z), Vector2(0.016, height), side)
			for drawer: int in 4:
				batch.plate(Vector3(x, 0.27 + drawer * 0.33, z), Vector2(0.16, 0.035), side)
	return height


static func _boiler(batch: PropBatch, length: float, width: float, ceiling: float) -> float:
	var radius: float = minf(width * 0.5, 0.55)
	var y: float = radius + 0.22
	var count: int = maxi(1, floori((length + 0.5) / 3.5))
	var step: float = length / count
	var tank: float = step - 0.35
	for i: int in count:
		var x: float = -length * 0.5 + (i + 0.5) * step
		batch.pipe(Vector3(x - tank * 0.5, y, 0), Vector3(x + tank * 0.5, y, 0), radius, 10, "prop", true)
		for end: float in [-1.0, 1.0]:
			batch.box(Vector3(x + end * tank * 0.3, y * 0.5, 0), Vector3(0.18, y, radius * 1.5), "trim")
		batch.pipe(Vector3(x, y + radius - 0.02, 0), Vector3(x, ceiling, 0), 0.09, 6)
		batch.box(Vector3(x + 0.35, y + radius * 0.5, radius * 0.9), Vector3(0.2, 0.2, 0.08), "trim")
	batch.pipe(Vector3(-length * 0.5, 0.14, 0), Vector3(length * 0.5, 0.14, 0), 0.07, 6)
	return y + radius


## 長桌兩側排滿椅子，末端多出一張。
static func _meeting_table(batch: PropBatch, length: float, width: float) -> float:
	var top: float = clampf(width - 0.6, 0.5, 0.95)
	var run: float = maxf(0.6, length - 1.1)
	batch.box(Vector3(-0.3, 0.74, 0), Vector3(run, 0.06, top))
	for x: float in [-1.0, 1.0]:
		batch.box(Vector3(-0.3 + x * run * 0.35, 0.36, 0), Vector3(0.1, 0.72, top * 0.6), "trim")
	var count: int = maxi(1, floori(run / 0.75))
	for side: float in [-1.0, 1.0]:
		for i: int in count:
			batch.push(Vector3(-0.3 - run * 0.5 + (i + 0.5) * run / count, 0, side * (width * 0.5 - 0.24)), 0 if side > 0.0 else 2)
			PropFurniture.chair(batch)
			batch.pop()
	batch.push(Vector3(length * 0.5 - 0.27, 0, 0), 1)
	PropFurniture.chair(batch)
	batch.pop()
	return 1.0


static func _seats(batch: PropBatch, length: float, width: float) -> float:
	var count: int = maxi(1, floori(length / 0.65))
	var step: float = length / count
	var back: float = minf(0.22, width * 0.5 - 0.08)
	for i: int in count:
		var x: float = -length * 0.5 + (i + 0.5) * step
		batch.box(Vector3(x, 0.44, back - 0.25), Vector3(step - 0.1, 0.09, 0.44))
		batch.box(Vector3(x, 0.76, back), Vector3(step - 0.1, 0.62, 0.09))
	for i: int in count + 1:
		var x: float = clampf(-length * 0.5 + i * step, -length * 0.5 + 0.035, length * 0.5 - 0.035)
		batch.box(Vector3(x, 0.32, back - 0.2), Vector3(0.07, 0.64, 0.46), "trim")
	return 1.07
