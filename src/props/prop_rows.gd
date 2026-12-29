extends RefCounted
## `aisles` 的長條設備：貨架、書架、檔案櫃、長會議桌、座椅排（鍋爐在 prop_plumbing.gd）。
## 畫在長 length（沿 X）、寬 width（沿 Z）的範圍內；座椅面向 -Z。回傳碰撞高度。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")
const PropFurniture: GDScript = preload("res://src/props/prop_furniture.gd")
const PropPlumbing: GDScript = preload("res://src/props/prop_plumbing.gd")

const BAY: float = 2.0


static func build(style: String, batch: PropBatch, length: float, width: float, ceiling: float, random: RandomNumberGenerator) -> float:
	match style:
		"bookshelf":
			return _bookshelf(batch, length, minf(width, 0.9), minf(2.3, ceiling - 0.2), random)
		"cabinets":
			return _cabinets(batch, length, minf(width, 1.1))
		"boiler":
			return PropPlumbing.boiler(batch, length, width, ceiling)
		"meeting_table":
			return _meeting_table(batch, length, width)
		"seats":
			return _seats(batch, length, minf(width, 0.9))
	return _rack(batch, length, minf(width, 1.1), minf(2.3, ceiling - 0.2))


## 空貨架：角鐵立柱、有捲邊的層板、兩端的斜撐。
static func _rack(batch: PropBatch, length: float, width: float, height: float) -> float:
	var bays: int = maxi(1, roundi(length / BAY))
	for i: int in bays + 1:
		var x: float = -length * 0.5 + 0.04 + i * (length - 0.08) / bays
		for z: float in [-1.0, 1.0]:
			batch.box(Vector3(x, height * 0.5, z * (width * 0.5 - 0.04)), Vector3(0.055, height, 0.055), "trim")
	for y: float in [0.16, 0.86, 1.56, height - 0.03]:
		batch.box(Vector3(0, y, 0), Vector3(length, 0.022, width))
		if batch.fine:
			for z: float in [-1.0, 1.0]:
				batch.box(Vector3(0, y - 0.012, z * (width * 0.5 - 0.008)), Vector3(length, 0.055, 0.016), "trim")
	if batch.fine:
		for end: float in [-1.0, 1.0]:
			var x: float = end * (length * 0.5 - 0.04)
			batch.pipe(Vector3(x, 0.16, -width * 0.5 + 0.05), Vector3(x, height - 0.05, width * 0.5 - 0.05), 0.012, 4)
	return height


static func _bookshelf(batch: PropBatch, length: float, width: float, height: float, random: RandomNumberGenerator) -> float:
	var bays: int = maxi(1, roundi(length / BAY))
	var step: float = length / bays
	batch.box(Vector3(0, height * 0.5, 0), Vector3(length, height, 0.04))
	for i: int in bays + 1:
		var x: float = -length * 0.5 + 0.025 + i * (length - 0.05) / bays
		batch.soft(Vector3(x, height * 0.5, 0), Vector3(0.05, height, width), "prop", 0.012)
	if batch.fine:
		batch.soft(Vector3(0, height - 0.01, 0), Vector3(length, 0.06, width + 0.02), "prop", 0.022)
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
				_books(batch, Vector3(x, y, z * (width * 0.25 + 0.03)), Vector3(run, tall, width * 0.4))
	return height


## 一排書，分成幾落高低不一的；起伏由尺寸推得，不另外抽亂數。
static func _books(batch: PropBatch, base: Vector3, size: Vector3) -> void:
	var groups: int = clampi(floori(size.x / 0.4), 1, 3) if batch.fine else 1
	var each: float = size.x / groups
	for i: int in groups:
		var mixed: float = fposmod((i + 1) * 0.618 + size.x * 3.7, 1.0)
		var tall: float = size.y - (0.07 * mixed if groups > 1 else 0.0)
		var deep: float = size.z - (0.05 * fposmod(mixed * 7.0, 1.0) if groups > 1 else 0.0)
		var x: float = base.x - size.x * 0.5 + (i + 0.5) * each
		batch.box(Vector3(x, base.y + tall * 0.5, base.z), Vector3(each - (0.012 if groups > 1 else 0.0), tall, deep), "trim")


## 兩排背對背的檔案櫃，抽屜縫用薄片、把手凸出。
static func _cabinets(batch: PropBatch, length: float, width: float) -> float:
	var height: float = 1.4
	batch.soft(Vector3(0, height * 0.5, 0), Vector3(length, height, width), "prop", 0.016)
	var count: int = maxi(1, floori(length / 0.6))
	var step: float = length / count
	for side: int in [-1, 1]:
		var z: float = side * (width * 0.5 + 0.004)
		for i: int in count:
			var x: float = -length * 0.5 + (i + 0.5) * step
			batch.plate(Vector3(x - step * 0.5 + 0.008, height * 0.5, z), Vector2(0.012, height - 0.04), side)
			for drawer: int in 4:
				var y: float = 0.27 + drawer * 0.33
				if not batch.fine:
					batch.plate(Vector3(x, y, z), Vector2(0.16, 0.035), side)
					continue
				batch.plate(Vector3(x, y - 0.21, z), Vector2(step - 0.04, 0.01), side)
				batch.box(Vector3(x, y, z + side * 0.008), Vector3(0.15, 0.028, 0.02), "trim")
	return height


## 長桌兩側排滿椅子，末端多出一張。
static func _meeting_table(batch: PropBatch, length: float, width: float) -> float:
	var top: float = clampf(width - 0.6, 0.5, 0.95)
	var run: float = maxf(0.6, length - 1.1)
	batch.soft(Vector3(-0.3, 0.74, 0), Vector3(run, 0.06, top), "prop", 0.028)
	for x: float in [-1.0, 1.0]:
		var leg: Vector3 = Vector3(-0.3 + x * run * 0.35, 0, 0)
		if not batch.fine:
			batch.box(leg + Vector3(0, 0.36, 0), Vector3(0.1, 0.72, top * 0.6), "trim")
			continue
		batch.lathe(leg, PackedVector2Array([Vector2(top * 0.32, 0), Vector2(top * 0.3, 0.035), Vector2(0.07, 0.08), Vector2(0.055, 0.64), Vector2(0.11, 0.71)]), 10)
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
		batch.soft(Vector3(x, 0.44, back - 0.25), Vector3(step - 0.1, 0.11, 0.44), "prop", 0.035)
		batch.soft(Vector3(x, 0.76, back), Vector3(step - 0.1, 0.62, 0.1), "prop", 0.035)
	for i: int in count + 1:
		var x: float = clampf(-length * 0.5 + i * step, -length * 0.5 + 0.035, length * 0.5 - 0.035)
		if not batch.fine:
			batch.box(Vector3(x, 0.32, back - 0.2), Vector3(0.07, 0.64, 0.46), "trim")
			continue
		batch.box(Vector3(x, 0.3, back - 0.2), Vector3(0.04, 0.6, 0.34), "trim")
		batch.soft(Vector3(x, 0.625, back - 0.22), Vector3(0.07, 0.05, 0.44), "trim", 0.022)
	return 1.07
