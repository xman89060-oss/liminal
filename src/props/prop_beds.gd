extends RefCounted
## 病床、旅館床、診療床、推床。座標與 prop_furniture.gd 相同。

const PropBatch: GDScript = preload("res://src/props/prop_batch.gd")

const WARD_HEIGHT: float = 2.05


## 床頭在 +Z。
static func bed(batch: PropBatch, size: Vector2) -> void:
	var head: float = size.y * 0.5
	batch.soft(Vector3(0, 0.23, 0), Vector3(size.x, 0.2, size.y), "trim", 0.025)
	batch.soft(Vector3(0, 0.43, -0.02), Vector3(size.x - 0.04, 0.2, size.y - 0.1), "prop", 0.065)
	batch.soft(Vector3(0, 0.575, head - 0.34), Vector3(size.x * 0.66, 0.12, 0.34), "prop", 0.055)
	# 蓋到一半的薄被與反摺
	batch.soft(Vector3(0, 0.535, -size.y * 0.17), Vector3(size.x, 0.05, size.y * 0.6), "prop", 0.022)
	batch.soft(Vector3(0, 0.555, head - 0.72), Vector3(size.x + 0.005, 0.055, 0.2), "trim", 0.025)
	if not batch.fine:
		batch.box(Vector3(0, 0.09, 0), Vector3(size.x - 0.1, 0.18, size.y - 0.1), "trim")
		batch.box(Vector3(0, 0.55, head - 0.04), Vector3(size.x, 1.0, 0.07), "trim")
		return
	for x: float in [-1.0, 1.0]:
		var post: float = x * (size.x * 0.5 - 0.035)
		batch.pipe(Vector3(post, 0, head - 0.035), Vector3(post, 1.0, head - 0.035), 0.033, 8)
		batch.lathe(Vector3(post, 1.0, head - 0.035), PackedVector2Array([Vector2(0.033, 0), Vector2(0.047, 0.03), Vector2(0.034, 0.065), Vector2(0, 0.078)]), 8)
		batch.pipe(Vector3(post, 0, -head + 0.05), Vector3(post, 0.34, -head + 0.05), 0.03, 8)
	batch.soft(Vector3(0, 0.74, head - 0.035), Vector3(size.x - 0.12, 0.44, 0.045), "trim", 0.018)


## 簾子整圈拉上，只看得到下方的床腳。
static func ward_bed(batch: PropBatch, size: Vector2) -> float:
	var inner: Vector2 = size - Vector2(0.4, 0.3)
	batch.soft(Vector3(0, 0.5, 0), Vector3(inner.x, 0.2, inner.y), "prop", 0.06)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var leg: Vector3 = Vector3(x * (inner.x * 0.5 - 0.05), 0, z * (inner.y * 0.5 - 0.05))
			var post: Vector3 = Vector3(x * (size.x * 0.5 - 0.025), 0, z * (size.y * 0.5 - 0.025))
			if not batch.fine:
				batch.box(leg + Vector3(0, 0.2, 0), Vector3(0.05, 0.4, 0.05), "trim")
				batch.box(post + Vector3(0, 1.03, 0), Vector3(0.05, 2.06, 0.05), "trim")
				continue
			batch.pipe(leg + Vector3(0, 0.09, 0), leg + Vector3(0, 0.42, 0), 0.022, 6)
			_wheel(batch, leg)
			batch.pipe(post, post + Vector3(0, WARD_HEIGHT, 0), 0.022, 6)
	for side: float in [-1.0, 1.0]:
		if not batch.fine:
			batch.box(Vector3(0, 1.18, side * (size.y * 0.5 - 0.025)), Vector3(size.x - 0.08, 1.66, 0.02))
			batch.box(Vector3(side * (size.x * 0.5 - 0.025), 1.18, 0), Vector3(0.02, 1.66, size.y - 0.08))
		batch.pipe(Vector3(-size.x * 0.5, WARD_HEIGHT, side * (size.y * 0.5 - 0.025)), Vector3(size.x * 0.5, WARD_HEIGHT, side * (size.y * 0.5 - 0.025)), 0.018, 6)
		batch.pipe(Vector3(side * (size.x * 0.5 - 0.025), WARD_HEIGHT, -size.y * 0.5), Vector3(side * (size.x * 0.5 - 0.025), WARD_HEIGHT, size.y * 0.5), 0.018, 6)
	if batch.fine:
		for turn: int in 4:
			var across: float = size.x if turn % 2 == 0 else size.y
			var out: float = (size.y if turn % 2 == 0 else size.x) * 0.5 - 0.025
			batch.push(Vector3.ZERO, turn)
			batch.pleats(Vector3(0, 1.18, out), Vector2(across - 0.08, 1.66))
			batch.pop()
	return WARD_HEIGHT


static func exam_bed(batch: PropBatch, size: Vector2) -> void:
	var width: float = minf(0.7, size.x - 0.4)
	var x: float = -size.x * 0.5 + width * 0.5
	batch.soft(Vector3(x, 0.72, 0), Vector3(width, 0.12, size.y), "prop", 0.045)
	batch.soft(Vector3(x, 0.82, size.y * 0.5 - 0.22), Vector3(width - 0.04, 0.11, 0.4), "prop", 0.048)
	var stool: Vector3 = Vector3(size.x * 0.5 - 0.18, 0, 0)
	for z: float in [-1.0, 1.0]:
		var end: float = z * (size.y * 0.5 - 0.15)
		if not batch.fine:
			batch.box(Vector3(x, 0.33, end), Vector3(width - 0.1, 0.66, 0.06), "trim")
			continue
		for side: float in [-1.0, 1.0]:
			batch.pipe(Vector3(x + side * (width * 0.5 - 0.07), 0, end), Vector3(x + side * (width * 0.5 - 0.07), 0.67, end), 0.026, 8)
		batch.pipe(Vector3(x - width * 0.5 + 0.07, 0.22, end), Vector3(x + width * 0.5 - 0.07, 0.22, end), 0.018, 6)
	if batch.fine:
		# 床尾的紙捲
		batch.pipe(Vector3(x - width * 0.42, 0.6, -size.y * 0.5 + 0.08), Vector3(x + width * 0.42, 0.6, -size.y * 0.5 + 0.08), 0.06, 10, "prop", true)
	batch.pipe(stool, stool + Vector3(0, 0.46, 0), 0.03, 8)
	batch.lathe(stool, PackedVector2Array([Vector2(0.155, 0.46), Vector2(0.175, 0.48), Vector2(0.17, 0.51), Vector2(0.13, 0.53), Vector2(0, 0.535)]), 14, "prop")
	batch.lathe(stool, PackedVector2Array([Vector2(0.15, 0), Vector2(0.13, 0.03), Vector2(0.03, 0.06)]), 10)


static func gurney(batch: PropBatch, size: Vector2) -> void:
	batch.soft(Vector3(0, 0.66, 0), Vector3(size.x, 0.05, size.y), "trim", 0.016)
	batch.soft(Vector3(0, 0.74, 0), Vector3(size.x - 0.06, 0.11, size.y - 0.06), "prop", 0.045)
	batch.soft(Vector3(0, 0.83, size.y * 0.5 - 0.22), Vector3(size.x - 0.2, 0.09, 0.3), "prop", 0.04)
	for x: float in [-1.0, 1.0]:
		var rail: float = x * (size.x * 0.5 - 0.015)
		if not batch.fine:
			batch.box(Vector3(rail, 0.88, 0), Vector3(0.025, 0.025, size.y * 0.55), "trim")
		else:
			batch.pipe(Vector3(rail, 0.9, -size.y * 0.28), Vector3(rail, 0.9, size.y * 0.28), 0.014, 6, "trim", true)
			for z: float in [-0.26, 0.26]:
				batch.pipe(Vector3(rail, 0.66, size.y * z), Vector3(rail, 0.9, size.y * z), 0.01, 6)
		for z: float in [-1.0, 1.0]:
			var leg: Vector3 = Vector3(x * (size.x * 0.5 - 0.06), 0, z * (size.y * 0.5 - 0.1))
			if not batch.fine:
				batch.box(leg + Vector3(0, 0.38, 0), Vector3(0.04, 0.52, 0.04), "trim")
				batch.box(leg + Vector3(0, 0.06, 0), Vector3(0.06, 0.12, 0.12), "trim")
				continue
			batch.pipe(leg + Vector3(0, 0.11, 0), leg + Vector3(0, 0.66, 0), 0.02, 8)
			_wheel(batch, leg)
		if batch.fine:
			batch.pipe(Vector3(x * (size.x * 0.5 - 0.06), 0.26, -size.y * 0.5 + 0.1), Vector3(x * (size.x * 0.5 - 0.06), 0.26, size.y * 0.5 - 0.1), 0.014, 6)


## 腳輪：at 為地面上的點。
static func _wheel(batch: PropBatch, at: Vector3) -> void:
	batch.pipe(at + Vector3(-0.022, 0.05, 0), at + Vector3(0.022, 0.05, 0), 0.05, 8, "trim", true)
	batch.box(at + Vector3(0, 0.1, 0), Vector3(0.06, 0.035, 0.05), "trim")
