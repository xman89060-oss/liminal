extends RefCounted
## 數字與塗鴉的線條資料（2D 折線，單位公尺，x 向右、y 向上），以及貼到牆面的薄片三角形。
## 不用字型：牆上的字需要手寫的歪斜感，而且全部程序生成。

## 字形座標：寬 0.6、高 1
const GLYPH_WIDTH: float = 0.6
const ADVANCE: float = 0.8
const GLYPHS: Dictionary = {
	"0": [[0.15, 0, 0, 0.2, 0, 0.8, 0.15, 1, 0.45, 1, 0.6, 0.8, 0.6, 0.2, 0.45, 0, 0.15, 0]],
	"1": [[0.1, 0.75, 0.35, 1, 0.35, 0], [0.1, 0, 0.6, 0]],
	"2": [[0, 0.8, 0.15, 1, 0.45, 1, 0.6, 0.8, 0.6, 0.65, 0, 0, 0.6, 0]],
	"3": [[0, 0.85, 0.15, 1, 0.45, 1, 0.6, 0.85, 0.6, 0.65, 0.45, 0.52, 0.2, 0.52], [0.45, 0.52, 0.6, 0.38, 0.6, 0.15, 0.45, 0, 0.15, 0, 0, 0.15]],
	"4": [[0.45, 0, 0.45, 1, 0, 0.3, 0.6, 0.3]],
	"5": [[0.55, 1, 0.05, 1, 0, 0.55, 0.4, 0.6, 0.6, 0.4, 0.6, 0.15, 0.4, 0, 0.1, 0, 0, 0.1]],
	"6": [[0.55, 0.9, 0.4, 1, 0.2, 1, 0, 0.75, 0, 0.15, 0.15, 0, 0.45, 0, 0.6, 0.15, 0.6, 0.4, 0.45, 0.55, 0.15, 0.55, 0, 0.4]],
	"7": [[0, 1, 0.6, 1, 0.2, 0]],
	"8": [[0.15, 0.52, 0, 0.65, 0, 0.85, 0.15, 1, 0.45, 1, 0.6, 0.85, 0.6, 0.65, 0.45, 0.52, 0.15, 0.52, 0, 0.38, 0, 0.15, 0.15, 0, 0.45, 0, 0.6, 0.15, 0.6, 0.38, 0.45, 0.52]],
	"9": [[0.05, 0.1, 0.2, 0, 0.4, 0, 0.6, 0.25, 0.6, 0.85, 0.45, 1, 0.15, 1, 0, 0.85, 0, 0.6, 0.15, 0.45, 0.45, 0.45, 0.6, 0.6]],
	"+": [[0.05, 0.5, 0.55, 0.5], [0.3, 0.25, 0.3, 0.75]],
	"-": [[0.05, 0.5, 0.55, 0.5]],
}
## 通道外觀的塗鴉，座標範圍 -0.5～0.5。鍵值需涵蓋 EscapePlan.KINDS。
const DOODLES: Dictionary = {
	"door": [
		[-0.25, -0.5, -0.25, 0.45, 0.25, 0.45, 0.25, -0.5],
		[0.12, -0.02, 0.15, 0.02, 0.18, -0.02, 0.15, -0.06, 0.12, -0.02],
		[-0.42, -0.5, 0.42, -0.5],
	],
	"stairs": [
		[-0.45, -0.45, -0.45, -0.25, -0.22, -0.25, -0.22, -0.05, 0.01, -0.05, 0.01, 0.15, 0.24, 0.15, 0.24, 0.35, 0.45, 0.35, 0.45, -0.45, -0.45, -0.45],
	],
	"elevator": [
		[-0.32, -0.5, -0.32, 0.22, 0.32, 0.22, 0.32, -0.5, -0.32, -0.5],
		[0, -0.5, 0, 0.22],
		[-0.23, 0.31, -0.15, 0.47, -0.07, 0.31, -0.23, 0.31],
		[0.07, 0.47, 0.15, 0.31, 0.23, 0.47, 0.07, 0.47],
	],
	"wall": [
		[-0.5, -0.4, -0.5, 0.4, 0.5, 0.4, 0.5, -0.4, -0.5, -0.4],
		[-0.17, -0.4, -0.17, 0.4],
		[0.17, -0.4, 0.17, 0.4],
		[-0.17, -0.2, 0.03, -0.4],
		[-0.17, 0.05, 0.17, -0.29],
		[-0.17, 0.3, 0.17, -0.04],
		[-0.02, 0.4, 0.17, 0.21],
	],
	"hole": [
		[0.42, -0.2, 0.36, -0.11, 0.21, -0.04, 0, -0.02, -0.21, -0.04, -0.36, -0.11, -0.42, -0.2, -0.36, -0.29, -0.21, -0.36, 0, -0.38, 0.21, -0.36, 0.36, -0.29, 0.42, -0.2],
		[-0.24, -0.11, -0.3, -0.27],
		[-0.06, -0.09, -0.16, -0.33],
		[0.12, -0.09, 0.02, -0.34],
		[0.28, -0.13, 0.2, -0.32],
		[0, 0.45, 0, 0.1],
		[-0.11, 0.22, 0, 0.09, 0.11, 0.22],
	],
}


static func text_width(text: String, height: float) -> float:
	return (text.length() * ADVANCE - (ADVANCE - GLYPH_WIDTH)) * height


## 左下角在 origin 的一行字。
static func text_lines(text: String, origin: Vector2, height: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for i: int in text.length():
		var offset: Vector2 = origin + Vector2(i * ADVANCE * height, 0)
		for raw: Array in GLYPHS.get(text[i], []):
			result.append(_points(raw, offset, height))
	return result


static func doodle_lines(kind: String, size: float) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for raw: Array in DOODLES.get(kind, []):
		result.append(_points(raw, Vector2.ZERO, size))
	return result


## 塗掉的痕跡：在矩形內來回亂劃。
static func scribble_line(center: Vector2, size: Vector2, random: RandomNumberGenerator) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	var steps: int = 11
	for i: int in steps + 1:
		var x: float = center.x - size.x / 2 + size.x * i / steps + random.randf_range(-0.03, 0.03)
		var side: float = 1.0 if i % 2 == 0 else -1.0
		result.append(Vector2(x, center.y + side * size.y / 2 * random.randf_range(0.5, 1.0)))
	return result


## 矩形外框的折線。
static func box_line(center: Vector2, size: Vector2) -> PackedVector2Array:
	var half: Vector2 = size / 2
	return PackedVector2Array([
		center + Vector2(-half.x, -half.y), center + Vector2(-half.x, half.y),
		center + Vector2(half.x, half.y), center + Vector2(half.x, -half.y),
		center + Vector2(-half.x, -half.y),
	])


## 折線轉成寬 width 的薄片。jitter > 0 時細分並擾動，像手寫。
static func add_lines(tool: SurfaceTool, lines: Array[PackedVector2Array], width: float, face: Transform3D, random: RandomNumberGenerator = null, jitter: float = 0.0) -> void:
	for line: PackedVector2Array in lines:
		var points: PackedVector2Array = line
		if random != null and jitter > 0.0:
			points = _rough(line, random, jitter)
		for i: int in points.size() - 1:
			var along: Vector2 = (points[i + 1] - points[i]).normalized() * width / 2
			var side: Vector2 = Vector2(-along.y, along.x)
			# 兩端各延長半個線寬，轉角才不會缺口。
			var a: Vector2 = points[i] - along
			var b: Vector2 = points[i + 1] + along
			add_quad(tool, [a - side, a + side, b + side, b - side], face)


## corners 依正面看順時針：左下、左上、右上、右下。depth 為離牆面的距離。
static func add_quad(tool: SurfaceTool, corners: Array, face: Transform3D, depth: float = 0.0) -> void:
	var normal: Vector3 = face.basis.z
	for index: int in [0, 1, 2, 0, 2, 3]:
		var point: Vector2 = corners[index]
		tool.set_normal(normal)
		tool.add_vertex(face * Vector3(point.x, point.y, depth))


static func _points(raw: Array, offset: Vector2, scale: float) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	for i: int in range(0, raw.size(), 2):
		result.append(offset + Vector2(raw[i], raw[i + 1]) * scale)
	return result


static func _rough(line: PackedVector2Array, random: RandomNumberGenerator, jitter: float) -> PackedVector2Array:
	var result: PackedVector2Array = PackedVector2Array()
	for i: int in line.size() - 1:
		var parts: int = maxi(1, ceili(line[i].distance_to(line[i + 1]) / 0.12))
		for part: int in parts:
			var point: Vector2 = line[i].lerp(line[i + 1], float(part) / parts)
			result.append(point + Vector2(random.randf_range(-jitter, jitter), random.randf_range(-jitter, jitter)))
	result.append(line[line.size() - 1] + Vector2(random.randf_range(-jitter, jitter), random.randf_range(-jitter, jitter)))
	return result
