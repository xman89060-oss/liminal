class_name ChunkPlan
extends RefCounted
## 一個 chunk 的純資料結果，不含任何節點。

class PlacedRoom:
	extends RefCounted
	var template: Dictionary
	var rotation: int
	var rect: Rect2i
	## key = Vector3i(chunk 內 x, z, 方向)，value = socket 類型
	var sockets: Dictionary = {}
	var seed: int
	## 長視線經過的橫列與直行（chunk 內 cell 編號），線上不放房內障礙物
	var clear_rows: PackedInt32Array = PackedInt32Array()
	var clear_columns: PackedInt32Array = PackedInt32Array()

	func has_tag(tag: String) -> bool:
		return tag in template.get("tags", [])


var coord: Vector2i
var zone: Dictionary
var rooms: Array[PlacedRoom] = []
## 每個 cell 對應的 rooms 索引，順序為 z * 16 + x
var cells: PackedInt32Array = PackedInt32Array()
## 開口：Vector3i(x, z, 方向) -> 類型。內部開口兩側都會登記。
var openings: Dictionary = {}
## 本 chunk 有通道時為通道房間索引，否則為 -1
var passage_room: int = -1
## 目的地樓層 id，或 ESCAPE
var passage_to: String = ""
## 通道外觀，見 EscapePlan.KINDS
var passage_kind: String = ""
## 線索所在房間索引與種類；沒有線索時為 -1 與空字串
var clue_room: int = -1
var clue: String = ""


func room_at(x: int, z: int) -> int:
	return cells[z * MapGenerator.SIZE + x]
