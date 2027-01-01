# 模組介面

所有任務依這份契約同時開發，不必等其他模組完成。需要對方時，在自己的測試場景用最簡單的替身。
**不可自行更改介面**；真的必須改時，停下來回報，由整合任務修改。

## 共通
- 原點在 chunk 西北角地面；+X 東、+Z 南、+Y 上；單位公尺。chunk 邊長 = `16 × level.cell_size`。
- 碰撞層：1 世界、2 玩家、3 觸發區。
- 開口：`wide` 整格無牆；`open` 寬 80%、高到天花板；`door` 寬 1.2 m（不超過 cell 的 60%）、高 2.1 m。
- `surface` 名稱：`wall`、`floor`、`ceiling`、`pillar`、`prop`、`trim`、`water`。
- 每個 chunk 的預算：draw call 40 以內、三角形 3 萬以內。

## 各模組
| 模組 | 檔案 | 對外介面 |
|---|---|---|
| 外觀 | `src/visual/level_look.gd` `LevelLook` | `static create(level: Dictionary) -> LevelLook`；`material(surface: String) -> Material`（同名回傳同一實例）；`environment(zone: Dictionary) -> Environment`；`lamp_mesh() -> Mesh` |
| 房間 | `src/build3d/room_builder.gd` `RoomBuilder` | `static build(plan: ChunkPlan, level: Dictionary, look: LevelLook) -> Node3D`（整個 chunk 的牆、地、頂、碰撞）；`static lamps(plan, level) -> PackedVector3Array` |
| 裝飾 | 見下表 | 一律 `static build(plan: ChunkPlan, level: Dictionary, look: LevelLook) -> Node3D`，沒有內容時回傳 `null` |
| 玩家 | `src/player/player.tscn` `Player` | `peer_id: int = 1`；`water_depth: float`；`look_sensitivity: float = 1.0`（滑鼠與觸控轉視角的倍率）；`set_input_enabled(on: bool)`；signal `stepped(surface: String)`；加入群組 `players`；相機節點 `Head/Camera` |
| 串流 | `src/stream/chunk_streamer.gd` `ChunkStreamer`（Node3D） | `setup(world_seed: int, level_id: String)`；`set_viewers(positions: Dictionary)`（peer_id -> Vector3）；`is_ready_at(position: Vector3) -> bool`；`step()`（做一個影格的工作量，載入黑幕下可多呼叫）；`look_factory`（`setup` 前可換）；signal `chunk_ready(coord: Vector2i)` |
| 聲音 | `src/audio/ambient_audio.gd` `AmbientAudio`（Node） | `play_level(level: Dictionary)`；`footstep(surface: String)` |
| 狀態 | `src/state/world_state.gd` `WorldState`（RefCounted） | `set_value(key: String, value: Variant)`；`get_value(key: String, fallback: Variant = null) -> Variant`；`to_dict()`；`from_dict(data: Dictionary)`；signal `changed(key: String, value: Variant)`；key 格式 `L0/x/z/名稱` |
| 存檔 | `src/state/save_game.gd` `SaveGame` | `static write(data: Dictionary) -> bool`；`static read() -> Dictionary`（沒有存檔時為空） |
| 選單 | `src/ui/main_menu.tscn` `MainMenu` | signal `start_requested(world_seed: int, resume: bool)` |
| 除錯面板 | `src/debug/debug_panel.gd` `DebugPanel` | `static allowed() -> bool`（網頁版網址帶 `?debug` 才建立面板）；`setup(world_seed: int, level_id: String)`（開始與換世界後呼叫）；signal `teleport_requested(peer_id: int, level_id: String, position: Vector3, yaw: float)`；不更動滑鼠鎖定 |
| 結局 | `src/ending/ending_screen.tscn` `EndingScreen` | `set_world_seed(world_seed: int)`；signal `restart_requested(world_seed: int)`、`quit_requested`；加入場景時清掉存檔，須先停掉遊戲世界 |

| 裝飾模組 | 檔案 | 依據 |
|---|---|---|
| 家具 `PropBuilder` | `src/props/prop_builder.gd` | `RoomLayout` 的 `blocks`、`aisles` 與房間 id |
| 水 `WaterBuilder` | `src/water/water_builder.gd` | 房間的 `water` 深度；水域為第 3 層 Area3D，進出時設定玩家 `water_depth` |
| 通道 `PassageBuilder` | `src/passage/passage_builder.gd` | `plan.passage_*`；內含 `PassageTrigger`，signal `entered(peer_id: int, plan: ChunkPlan)`，並加入群組 `passages` |
| 門牌與線索 `ClueBuilder` | `src/clue/clue_builder.gd` | `plan.coord`、`plan.clue_*`、`EscapePlan`；開始、讀檔、換種子時先呼叫 `static setup(world_seed: int)`，否則只有門牌 |

牆體障礙物（`pillars`、`stubs`、`partitions`）由 `RoomBuilder` 建立，`blocks`、`aisles` 由 `PropBuilder` 建立，兩者都要有碰撞。

`src/game/`（只有整合任務可改）：`game.tscn` 把以上模組組合起來，在主選單、`GameWorld`、結局畫面之間切換。`GameWorld` 負責切換世界：`travel(level_id, chunk, pose)`；signal `quit_requested`、`escaped(world_seed: int)`。

## 立體地圖（M6，對應任務合併後生效）
資料格式與規則見 `docs/vertical.md`。沒有 `decks`、`relief` 的資料行為不變；以下改動不得讓現有呼叫端失效。

| 模組 | 新增或變更 | 任務 |
|---|---|---|
| 資料 | 世界 `decks`、`theme.sky`；房間 `relief`、`link`、`sockets_top`；tag `link` | M6-A（驗證） |
| `RoomRelief`（`src/world/room_relief.gd`） | `static pieces(room: ChunkPlan.PlacedRoom, level: Dictionary) -> Array[Dictionary]`（chunk 本地公尺；`{"rect": Rect2, "from": float, "to": float, "dir": int, "fill": String}`，平面時 `from == to`，坡面時 `dir` 為上坡方向，0～3 = N/E/S/W；只列高度不是 0 的部分）；`static height_at(plan: ChunkPlan, level: Dictionary, point: Vector2) -> float` | M6-A |
| `MapGenerator` | `generate(coord: Vector2i, deck: int = 0)`；`slab_links(coord: Vector2i, slab: int) -> Array[Dictionary]`（`{"template": Dictionary, "turn": int, "rect": Rect2i}`）；`link_chunk_for(coord: Vector2i) -> Vector2i` | M6-C |
| `ChunkPlan` | `deck: int = 0`；`PlacedRoom.link_side: int`（0 無、1 下端、2 上端、3 深井） | M6-C |
| `LevelData` | `static deck_at(y: float, level: Dictionary) -> int`；`static deck_y(deck: int, level: Dictionary) -> float` | M6-C |
| `ChunkStreamer` | chunk 以 `(x, deck, z)` 管理，節點 `y = deck_y`；`is_ready_at` 依 `y` 判斷層；只在觀察者所在層顯示 chunk 內名為 `DepthShell` 的節點；`signal chunk_ready(coord: Vector2i)` 簽名不變 | M6-E |
| `Player` | `wade_surface: String = "water"`（水域設定；球池為 `"balls"`）；`water_depth` = 液面 − 腳底 | M6-B |
| `AmbientAudio` | `footstep` 接受 `"balls"` | M6-F |
| 表面 shader | uniform `deck_pitch`、`deck_lowest`、`deck_highest`、`base_y` | M6-D |
| `WaterBuilder` | 水面網格的 `UV2.x` = 該處實際水深（公尺），水的 shader 不可再用世界高度當水深 | M6-B |

