# 後室探索遊戲

第一人稱 3D 漫遊遊戲：玩家從黃色迷宮出發，穿過通道進入一個個不同的世界，蒐集線索，尋找幾乎不可能找到的真正出口。氛圍是孤獨、壓抑、日常的異樣感。目前只做後室，不加入 SCP 或其他設定。
Godot 4.8、GDScript。在雲端開發，輸出成網頁，用手機或電腦的瀏覽器遊玩。目前單人，未來最多 4 人連線。免費、非商業。

## 指令
- 找不到 `godot` 指令時（雲端），先執行：`CLAUDE_CODE_REMOTE=true bash .claude/hooks/install_godot.sh`
- 檢查（語法＋資料＋測試）：`godot --headless --no-header -s tools/check.gd`
- 輸出俯視圖到 `build/`：`godot --headless --no-header -s tools/render_map.gd -- L0 種子 邊長 像素`
- 新增 `class_name` 或資源後，先執行：`godot --headless --no-header --import`

## 目錄
- `src/world/` 地圖生成（純資料）；其他 `src/` 模組與檔名見 `docs/interfaces.md`
- `data/levels/` 世界（程式中稱 level）｜`data/rooms/` 房間模板｜`data/registry.json` 允許值清單
- `docs/roadmap.md` 任務表｜`docs/interfaces.md` 模組介面｜`docs/workflow.md` 分派與合併規則｜`docs/STATUS.md` 進度
- `docs/design.md` 通道、線索、逃脫、操作｜`docs/maps.md` 各世界設計｜`docs/worldgen.md` 生成演算法

## 不可違反的架構規則
1. **決定性**：同一個 `(world_seed, level_id, chunk)` 永遠生成相同結果，不受造訪順序、時間、玩家數影響。世界生成禁用 `randi()`、`randf()`、`shuffle()`、`pick_random()` 等全域亂數，只用由座標雜湊建立的 `RandomNumberGenerator`。
2. **資料與邏輯分離**：房間、樓層、文本只寫在 `data/`，程式碼不可寫死。
3. **為連線預留**：
   - 不可假設只有一個玩家；用 `peer_id` 找玩家，單人時為 1。
   - 世界狀態的改變（開門、拾取）一律經過 `WorldState`，只存「與初始生成的差異」。
   - 生成邏輯不可讀取玩家、相機或 UI。
4. **全部程序生成**：幾何、材質用程式產生，不依賴外部模型或貼圖。
5. **網頁限制**：只用 Compatibility 渲染；沒有執行緒，耗時工作要分散到多個影格；連線不可用 ENet；網頁沒有系統中文字型，要顯示中文須內附字型。觸控與鍵鼠都要能操作。

## 工作方式
- 收到任務編號（如 `M1-B`）時使用 `next` skill。文件用 grep 取需要的段落，不要整份讀。
- 多個工作階段同時開發：只改自己任務「範圍」內的檔案，不可更改介面。
- 只負責分派的工作階段：依 `docs/workflow.md`，自己不寫程式。
- 直接修改檔案。改完執行檢查，通過才算完成；失敗就修到通過。
- 只做被要求的範圍。`rules`、`entities`、`interactions` 是預留欄位，未到對應里程碑不要實作。
- 需求不明且做錯代價高時先問一個問題，其餘自行判斷並說明選擇。
- 不確定 Godot API 時查證，不要猜。需要大量查網頁時交給 `researcher` subagent。
- 畫面與手感無法由 headless 檢查，請列出要使用者親自確認的項目。

## 輸出
- 對話、文件、註解用繁體中文（台灣用語）；變數、JSON key、技術術語用英文。
- 完成後用 5 行內說明：改了什麼、檢查結果、使用者要確認什麼。不要貼出已寫入檔案的程式碼。
