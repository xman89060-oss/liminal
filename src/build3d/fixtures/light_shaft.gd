extends RefCounted
## 深池中央的一道光：高而暗的天花板上只有一個圓形天窗，光柱落進一個看不到底的黑色深處。
## 全是外觀，沒有碰撞；可以涉水走進光裡。

const Parts: GDScript = preload("res://src/build3d/fixtures/parts.gd")

const SEGMENTS: int = 40
const BEAM_RINGS: int = 6
## 光柱到水面時比天窗寬的倍數
const SPREAD: float = 1.7
const COLLAR: float = 0.35


static func draw(mesher: ChunkMesher, room: ChunkPlan.PlacedRoom, level: Dictionary) -> void:
	var params: Dictionary = room.template.get("params", {})
	var cell: float = level["cell_size"]
	var height: float = WallBoxes.room_height(room, level)
	var water: float = float(room.template.get("water", 0.0))
	var rect: Rect2 = Rect2(Vector2(room.rect.position) * cell, Vector2(room.rect.size) * cell)
	var center: Vector3 = Vector3(rect.get_center().x, 0, rect.get_center().y)
	var opening: float = float(params.get("beam_radius", 1.4))
	var pit: float = float(params.get("pit_radius", 6.0))

	Parts.face(mesher, "ceiling_dim", [
		Vector3(rect.position.x, height, rect.position.y), Vector3(rect.end.x, height, rect.position.y),
		Vector3(rect.end.x, height, rect.end.y), Vector3(rect.position.x, height, rect.end.y)], Vector3.DOWN)

	var top: Vector3 = center + Vector3.UP * (height - 0.02)
	Parts.ring(mesher, "oculus", top, Vector3.DOWN, 0.0, opening, SEGMENTS)
	_wall(mesher, "wall", center, opening, height - COLLAR, height, true)
	_wall(mesher, "wall", center, opening + 0.3, height - COLLAR, height, false)
	Parts.ring(mesher, "trim", center + Vector3.UP * (height - COLLAR), Vector3.DOWN, opening, opening + 0.3, SEGMENTS)

	_beam(mesher, center, opening, opening * SPREAD, height - COLLAR, water)
	Parts.ring(mesher, "glow", center + Vector3.UP * (water + 0.015), Vector3.UP, 0.0, opening * SPREAD * 1.15, SEGMENTS)
	Parts.ring(mesher, "pit", center + Vector3.UP * 0.008, Vector3.UP, 0.0, pit, SEGMENTS)
	Parts.ring(mesher, "shade", center + Vector3.UP * (water + 0.008), Vector3.UP, 0.0, pit, SEGMENTS)
	Parts.ring(mesher, "rim", center + Vector3.UP * 0.014, Vector3.UP, pit, pit + 0.45, SEGMENTS * 2)


static func _wall(mesher: ChunkMesher, surface: String, center: Vector3, radius: float, bottom: float, top: float, inward: bool) -> void:
	for s: int in SEGMENTS:
		var from: Vector3 = Vector3(cos(TAU * s / SEGMENTS), 0, sin(TAU * s / SEGMENTS))
		var to: Vector3 = Vector3(cos(TAU * (s + 1) / SEGMENTS), 0, sin(TAU * (s + 1) / SEGMENTS))
		var flip: float = -1.0 if inward else 1.0
		mesher.patch(surface, PackedVector3Array([
			center + from * radius + Vector3.UP * top, center + to * radius + Vector3.UP * top,
			center + to * radius + Vector3.UP * bottom, center + from * radius + Vector3.UP * bottom]),
			PackedVector3Array([from * flip, to * flip, to * flip, from * flip]))


## 上窄下寬的光柱。UV.y 在水面為 0、頂端為 1。
static func _beam(mesher: ChunkMesher, center: Vector3, top_radius: float, bottom_radius: float, top: float, bottom: float) -> void:
	for i: int in BEAM_RINGS:
		var upper: float = 1.0 - float(i) / BEAM_RINGS
		var lower: float = 1.0 - float(i + 1) / BEAM_RINGS
		for s: int in SEGMENTS:
			var corners: PackedVector3Array = PackedVector3Array()
			var normals: PackedVector3Array = PackedVector3Array()
			var uvs: PackedVector2Array = PackedVector2Array()
			for pick: Vector2 in [Vector2(s, upper), Vector2(s + 1, upper), Vector2(s + 1, lower), Vector2(s, lower)]:
				var out: Vector3 = Vector3(cos(TAU * pick.x / SEGMENTS), 0, sin(TAU * pick.x / SEGMENTS))
				var radius: float = lerpf(bottom_radius, top_radius, pick.y)
				corners.append(center + out * radius + Vector3.UP * lerpf(bottom, top, pick.y))
				normals.append(out)
				uvs.append(Vector2(pick.x / SEGMENTS, pick.y))
			mesher.patch("beam", corners, normals, uvs)
