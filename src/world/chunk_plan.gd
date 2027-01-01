class_name ChunkPlan
extends RefCounted
## 一個 chunk 的純資料結果，不含任何節點。

class PlacedRoom:
	extends RefCounted
	## link_side 的值：連通件的下端（開口在天花板）、上端（開口在地板）、深井（兩者皆是）
	const LINK_NONE: int = 0
	const LINK_LOWER: int = 1
	const LINK_UPPER: int = 2
	const LINK_SHAFT: int = 3

	var template: Dictionary
	var rotation: int
	var rect: Rect2i
	## key = Vector3i(chunk 內 x, z, 方向)，value = socket 類型
	var sockets: Dictionary = {}
	var seed: int
	## 長視線經過的橫列與直行（chunk 內 cell 編號），線上不放房內障礙物
	var clear_rows: PackedInt32Array = PackedInt32Array()
	var clear_columns: PackedInt32Array = PackedInt32Array()
	var link_side: int = LINK_NONE

	func has_tag(tag: String) -> bool:
		return tag in template.get("tags", [])


var coord: Vector2i
## 所在層；0 是基準層
var deck: int = 0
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


## 把房間記進 rooms 並佔用它的 cell。
func add_room(room: PlacedRoom) -> void:
	for z: int in range(room.rect.position.y, room.rect.end.y):
		for x: int in range(room.rect.position.x, room.rect.end.x):
			cells[z * MapGenerator.SIZE + x] = rooms.size()
	rooms.append(room)


func room_at(x: int, z: int) -> int:
	return cells[z * MapGenerator.SIZE + x]
