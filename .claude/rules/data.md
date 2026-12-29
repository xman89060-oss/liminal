---
paths:
  - "data/**"
---

# 資料格式

共通：cell 邊長由樓層的 `cell_size`（公尺）決定；座標 `[x, z]` 從 0 開始。方向 N = -Z、E = +X、S = +Z、W = -X。
欄位等於預設值時省略。每筆資料寫成一行，方便搜尋與比對。改完執行檢查。

## `rooms/<level>.json`：陣列
| 欄位 | 必填 | 說明 |
|---|---|---|
| `id` | 是 | `<level>_<英文描述>`，全域唯一 |
| `footprint` | 是 | `[寬, 深]`，單位 cell，各 1～8 |
| `sockets` | 是 | 可開口位置，字串 `"x,z,方向"` 或 `"x,z,方向,類型"`；必須在外緣。類型：`wide` 無牆相通、`open` 寬開口（預設）、`door` 門 |
| `weight` | | 預設 10，越大越常見 |
| `rotatable` | | 預設 true，允許 90° 旋轉 |
| `layout` / `params` | | 內部配置產生器與參數，預設 `empty` / `{}` |
| `tags` | | `filler`、`passage`、`landmark`、`corridor`、`open`、`maze`、`small`；區域依 tag 調整權重 |
| `water` | | 水深（公尺），0～1.2 |
| `height_scale` | | 天花板高度倍率，預設 1 |
| `note` | | 一句話的空間特色，程式不使用 |
| `rules` `entities` `interactions` | | 預留，目前省略 |

- `sockets` 是「允許開口」的位置，實際開哪些由生成器決定。
- 每個樓層必須有一個 1×1、四面皆可開口、不帶 `params` 的 `filler`，以及至少一個 `passage` 房間。
- `passage` 房間的 socket 一律是 `door`。
- 新的 `layout` 或 tag 要先加入 `registry.json`；新的 `layout` 還要在 `src/world/room_layout.gd` 實作。

## `levels/<level>.json`：物件
`id`、`name`、`cell_size`、`height`、`theme`（顏色、燈光、霧、環境音參數）、`border_openings` `[min, max]`、`border_type`（`wide` 或 `open`）、`loop_rate` 0～1、`passages` `[{"to","weight"}]`、`passage_region`（每 N×N 個 chunk 保證一條通道）、`passage_rate`（其他 chunk 出現通道的機率）、`escape`（可省略，true 表示真正出口可能在此）、`zones` `[{"id","weight","light","bias":{tag: 權重倍率}}]`。
每個世界都必須能從 L0 抵達，也能回到 L0；改動連結時同步更新 `docs/maps.md`。
