class_name PassageTrigger
extends Area3D
## 通道的觸發區。只回報「誰走進了哪一條」，切換世界由整合端處理。

signal entered(peer_id: int, plan: ChunkPlan)

const WORLD_TRIGGER_LAYER: int = 1 << 2
const PLAYER_LAYER: int = 1 << 1

var plan: ChunkPlan


func _init(source: ChunkPlan = null) -> void:
	plan = source
	name = "PassageTrigger"
	collision_layer = WORLD_TRIGGER_LAYER
	collision_mask = PLAYER_LAYER
	monitorable = false
	add_to_group("passages")
	# 延後呼叫：接收端通常會立刻卸載世界，在物理回呼中移除節點會出錯。
	body_entered.connect(_on_body_entered, CONNECT_DEFERRED)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("players"):
		entered.emit(int(body.get("peer_id")), plan)
