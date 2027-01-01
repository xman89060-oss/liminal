# 任務表

所有任務都用 Sonnet 執行。標示 ★ 的任務開 PR 前要由 Opus 檢核，其他任務只需自動檢查。每個任務只改「範圍」內的檔案與自己的 `tests/test_*.gd`。
介面見 `docs/interfaces.md`。「依賴」欄空白者隨時可以開工，不必等前一階段。

## M0 地圖設計（完成）

## M1 走進第一個房間
M1-A～F 與整合 M1-X 已合併（單一 L0 chunk 可走動，主場景 `src/game/game.tscn`）。

**驗收（使用者）**：用手機瀏覽器走動，不穿牆，看起來像後室。

## M2 無限黃廳與通道
M2-A～F 與整合 M2-X 已合併（無限地圖、五種通道切換世界、家具、水、門牌與線索、讀檔）。

## M3 八個世界的風格
M3-1～7、M3-S、M3-R 與整合 M3-X 已合併（八個世界各有材質、燈具、氣氛與環境聲，每世界加 6 種房間）。

**驗收（使用者）**：八個世界憑畫面就能分辨，氣氛正確。

## M4 逃脫
M4-A、M4-B 與整合 M4-X 已合併（主選單到結局的完整流程、真假出口、結局後重新開始）。

**驗收（使用者）**：能從頭玩到結局。

## M5 四人連線（依序，全部 ★）
1. 選擇連線方式與伺服器　2. 主機與加入　3. 同步狀態與結局

## M6 立體地圖與新世界（排在 M5 之前）
設計：`docs/vertical.md`、`docs/new-worlds.md`；介面見 `docs/interfaces.md` 末段。
前置：所有任務等「比例與深度感」修正 PR 合併；D、G、W8～W10 另外要等「材質逼真度」PR。M6-F 都不必等。

| 任務 | 內容 | 範圍 | 依賴 | ★ |
|---|---|---|---|---|
| M6-A | 高低差與連通件的資料驗證、`RoomRelief` 純函式（`vertical.md`） | `src/world/room_relief.gd`、`tools/data_validator.gd`、`data/registry.json` | 前置 | ★ |
| M6-B | 高低差建構：下沉、高台、坡道、下沉水池（`vertical.md` 高低差） | `src/build3d/`、`src/water/`、`src/player/` | A | ★ |
| M6-X1 | 整合高低差：落點與讀檔；L0 坡道與下沉區（`vertical.md`） | `src/game/`、`src/clue/`、`src/debug/`（改用 `height_at`）、`data/levels/L0.json`、`data/rooms/L0.json`、`docs/` | B | ★ |
| M6-C | 生成層、地洞、坡道、樓梯、深井（`vertical.md` 層與連通件） | `src/world/`（不含 `room_relief.gd`） | A | ★ |
| M6-D | 層的建構與外觀：樓板開口、連通件、假深度、相對層高的 shader、L3 水面改用 `UV2` 水深（`vertical.md` 建構與串流） | `src/build3d/`、`src/visual/` | B、C | ★ |
| M6-E | 串流多層（`vertical.md` 建構與串流） | `src/stream/` | C | ★ |
| M6-I | L3 真正下沉的水池與深水區（`vertical.md` 各世界配置） | `data/levels/L3.json`、`data/rooms/L3.json` | X1、D | |
| M6-F | 新聲音：球池腳步、風、蟲鳴、電梯鈴（`new-worlds.md`） | `src/audio/` | 無 | |
| M6-X2 | 整合層：換層、門牌層號、除錯換層；L0 開 −1～1 層（`vertical.md`） | `src/game/`、`src/debug/`、`src/clue/`、`data/levels/L0.json`、`data/rooms/L0.json`、`docs/` | D、E、X1 | ★ |
| M6-G | 異常細節；L4、L5 高低差（`vertical.md` 異常細節） | `src/props/`、`data/rooms/`（L4、L5） | X1 | |
| M6-H | L1、L2、L6、L7 加層與高低差（`vertical.md` 各世界配置） | `data/levels/`、`data/rooms/`（L1、L2、L6、L7） | X2 | |
| M6-W8 | 無限飯店（`new-worlds.md` L8） | `data/`（L8）、`src/visual/looks/l8.gd`、`data/levels/L4.json`（只加通道） | X2、F | |
| M6-W9 | 球池樂園（`new-worlds.md` L9） | `data/`（L9）、`src/visual/looks/l9.gd`、`src/water/`、`data/levels/L3.json`（只加通道） | X1、D、F、I | ★ |
| M6-W10 | 夜間郊區（開放式）（`new-worlds.md` L10） | `data/`（L10）、`src/visual/`（`level_look.gd`、`looks/l10.gd`）、`src/build3d/`、`src/clue/`、`data/levels/L5.json`（只加通道） | X2、F | ★ |
| M6-X3 | 整合新世界：交叉通道、逃脫模擬、效能、網頁實測（`new-worlds.md`） | `src/game/`、`src/debug/`、`tools/`（`sim_world.gd` 認得連通件的不可走格與 `relief` 水深）、`data/levels/`（通道與調整）、`docs/` | G、H、I、W8、W9、W10 | ★ |

W8～W10 可以另外修改因新世界而失效的既有測試，但只能為新世界加例外，不可放寬原有世界的檢查。

**驗收（使用者，手機瀏覽器）**
- X1：L0 的坡道與下沉區走得順，不卡、不掉出地圖。
- X2：能掉進地洞、看得到下層、找得到路回來；有深度感；約 30 FPS。
- X3：三個新世界一眼能分辨，走得進也回得來。

## 之後再決定
實體追逐、解謎、SCP 檔案、Windows 版
