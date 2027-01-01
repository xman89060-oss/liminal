class_name RoomConnector
extends RefCounted
## 決定 chunk 內相鄰房間之間哪些 socket 打開。


## 以隨機生成樹連接全部房間，其餘依 loop_rate 開啟。成功回傳空陣列；
## 有房間連不到時不開任何口，回傳各房間所屬的群組（union-find）供修復。
static func link(plan: ChunkPlan, loop_rate: float, random: RandomNumberGenerator) -> PackedInt32Array:
	var links: Dictionary = _candidates(plan)
	var parent: PackedInt32Array = PackedInt32Array(range(plan.rooms.size()))
	var tree: Array[Vector3i] = []
	var spare: Array[Vector3i] = []
	for pair: Vector2i in MapRandom.shuffled(links.keys(), random):
		var options: Array = links[pair]
		var pick: Vector3i = options[random.randi_range(0, options.size() - 1)]
		var a: int = root(parent, pair.x)
		var b: int = root(parent, pair.y)
		if a == b:
			spare.append(pick)
		else:
			parent[a] = b
			tree.append(pick)
		for option: Vector3i in options:
			if option != pick:
				spare.append(option)
	if tree.size() != plan.rooms.size() - 1:
		return parent
	for socket: Vector3i in tree:
		open(plan, socket)
	for socket: Vector3i in spare:
		if random.randf() < loop_rate:
			open(plan, socket)
	return PackedInt32Array()


## socket 與它對面的 socket 一起打開。
static func open(plan: ChunkPlan, socket: Vector3i) -> void:
	var next: Vector2i = Vector2i(socket.x, socket.y) + MapGenerator.STEP[socket.z]
	var twin: Vector3i = Vector3i(next.x, next.y, (socket.z + 2) % 4)
	var a: String = plan.rooms[plan.room_at(socket.x, socket.y)].sockets[socket]
	var b: String = plan.rooms[plan.room_at(next.x, next.y)].sockets[twin]
	var type: String = a if a == b else ("door" if "door" in [a, b] else "open")
	plan.openings[socket] = type
	plan.openings[twin] = type


static func root(parent: PackedInt32Array, index: int) -> int:
	while parent[index] != index:
		index = parent[index]
	return index


## 相鄰房間兩側都有 socket 的位置。只看東、南方向，避免重複。
static func _candidates(plan: ChunkPlan) -> Dictionary:
	var links: Dictionary = {}
	for index: int in plan.rooms.size():
		for socket: Vector3i in plan.rooms[index].sockets:
			if socket.z != MapGenerator.E and socket.z != MapGenerator.S:
				continue
			var next: Vector2i = Vector2i(socket.x, socket.y) + MapGenerator.STEP[socket.z]
			if next.x >= MapGenerator.SIZE or next.y >= MapGenerator.SIZE:
				continue
			var other: int = plan.room_at(next.x, next.y)
			if not plan.rooms[other].sockets.has(Vector3i(next.x, next.y, (socket.z + 2) % 4)):
				continue
			var pair: Vector2i = Vector2i(mini(index, other), maxi(index, other))
			if not links.has(pair):
				links[pair] = []
			links[pair].append(socket)
	return links
