extends RefCounted
## 一個 chunk 的俯視圖，給表面 shader 做接觸陰影。
## R = 該像素被落地牆體覆蓋的比例，G = 天花板高度 / CEILING_RANGE。

const SIZE: int = 128
## 與 surface.gdshader 一致
const CEILING_RANGE: float = 16.0
## 底部高於這個值的方塊是門楣，不在地上造成陰影
const FLOOR_STANDING: float = 1.0


static func bake(plan: ChunkPlan, level: Dictionary, boxes: Array[WallBoxes.Box]) -> ImageTexture:
	var image: Image = paint(plan, level, boxes)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func paint(plan: ChunkPlan, level: Dictionary, boxes: Array[WallBoxes.Box]) -> Image:
	var cell: float = level["cell_size"]
	var texel: float = MapGenerator.SIZE * cell / SIZE
	var data: PackedByteArray = PackedByteArray()
	data.resize(SIZE * SIZE * 2)
	var per_cell: int = SIZE / MapGenerator.SIZE
	for room: ChunkPlan.PlacedRoom in plan.rooms:
		var height: int = clampi(roundi(WallBoxes.room_height(room, level) / CEILING_RANGE * 255.0), 0, 255)
		for y: int in range(room.rect.position.y * per_cell, room.rect.end.y * per_cell):
			for x: int in range(room.rect.position.x * per_cell, room.rect.end.x * per_cell):
				data[(y * SIZE + x) * 2 + 1] = height
	var solid: PackedFloat32Array = PackedFloat32Array()
	solid.resize(SIZE * SIZE)
	for box: WallBoxes.Box in boxes:
		if box.aabb.position.y >= FLOOR_STANDING:
			continue
		var from: Vector2 = Vector2(box.aabb.position.x, box.aabb.position.z) / texel
		var to: Vector2 = Vector2(box.aabb.end.x, box.aabb.end.z) / texel
		for y: int in range(maxi(0, floori(from.y)), mini(SIZE, ceili(to.y))):
			var cover_y: float = minf(to.y, y + 1) - maxf(from.y, y)
			for x: int in range(maxi(0, floori(from.x)), mini(SIZE, ceili(to.x))):
				solid[y * SIZE + x] += cover_y * (minf(to.x, x + 1) - maxf(from.x, x))
	for i: int in SIZE * SIZE:
		data[i * 2] = mini(255, roundi(solid[i] * 255.0))
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RG8, data)
